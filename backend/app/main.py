"""AtLast Reel Studio API.

    POST   /api/reels                 upload photos/videos (+ options) -> {id}
    GET    /api/reels/{id}            status, progress, and the result when done
    GET    /api/reels/{id}/video      the finished MP4 (supports Range for streaming)
    GET    /api/reels/{id}/poster     a JPEG still for previews
    DELETE /api/reels/{id}            remove a job and its files
    POST   /api/reels/{id}/export     the same reel in another size (9:16, 4:5, 1:1, 16:9)
    GET    /api/vibes                 the styles the app can offer
    GET    /api/recipes               the 58 ready-made themes
    GET    /api/looks                 the 112 AI looks
    POST   /api/portraits             a selfie + a look -> {id}
    GET    /api/portraits/{id}        status and image links
    GET    /api/me                    plan, AI pictures left and this month's usage
    GET    /api/admin/stats           this month's numbers (header X-Admin-Token = ADMIN_TOKEN)
"""
from __future__ import annotations

import json
import logging
import os
import re
import shutil
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict, dataclass, field

from fastapi import Body, FastAPI, File, Form, Header, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse

from app import accounts
from app.accounts import Usage, user_id
from engine import aigen
from engine.edits import EditOptions
from engine.looks import LOOKS
from engine.plan import ASPECTS
from engine.recipes import CATEGORIES, RECIPES
from engine.media import AUDIO_EXT, PHOTO_EXT, VIDEO_EXT
from engine.music import VIBES
from engine.pipeline import ReelRequest, make_reel

log = logging.getLogger("reels")

DATA_DIR = os.environ.get("REELS_DATA", os.path.abspath("data"))
API_KEY = os.environ.get("REELS_API_KEY", "")  # empty = open (dev)
MAX_FILES = int(os.environ.get("REELS_MAX_FILES", 40))
MAX_FILE_MB = int(os.environ.get("REELS_MAX_FILE_MB", 500))
MAX_TOTAL_MB = int(os.environ.get("REELS_MAX_TOTAL_MB", 1500))
WORKERS = int(os.environ.get("REELS_WORKERS", 1))
KEEP_HOURS = float(os.environ.get("REELS_KEEP_HOURS", 24))

VIBE_INFO = {
    "energetic": {"label": "Energetic", "blurb": "Fast cuts on every beat", "emoji_free_icon": "bolt"},
    "chill": {"label": "Chill", "blurb": "Smooth fades, laid-back groove", "emoji_free_icon": "waves"},
    "cinematic": {"label": "Cinematic", "blurb": "Slow, wide and dramatic", "emoji_free_icon": "movie"},
}
ALLOWED = PHOTO_EXT | VIDEO_EXT


@dataclass
class Job:
    id: str
    created: float
    status: str = "queued"  # queued | working | done | failed
    stage: str = "queued"
    progress: float = 0.0
    message: str = "Waiting for a free studio"
    error: str | None = None
    result: dict | None = None
    options: dict = field(default_factory=dict)
    current_item: int | None = None  # upload index being worked on (for the live preview)
    previews: list = field(default_factory=list)  # [{"shot", "item", "light"}] finished shots
    owner: str = ""

    def public(self) -> dict:
        d = asdict(self)
        opts = d.pop("options", {}) or {}
        d.pop("owner", None)
        if opts.get("kind") == "portrait":
            d["kind"] = "portrait"
            d["settings"] = {"look": opts.get("look"), "count": opts.get("count")}
            if self.result:
                d["result"] = {"images": [f"/api/portraits/{self.id}/image/{k}" for k in range(len(self.result["images"]))],
                               "selfie_url": f"/api/portraits/{self.id}/selfie", "provider": self.result.get("provider")}
            return d
        d["kind"] = "reel"
        d["settings"] = ({k: opts.get(k) for k in ("vibe", "seconds", "title", "edit", "aspect", "recipe")}
                         | {"has_song": bool(opts.get("song")), "parent": opts.get("parent")})
        if self.result:
            d["result"] = {**self.result, "video_url": f"/api/reels/{self.id}/video",
                           "poster_url": f"/api/reels/{self.id}/poster"}
        return d


class Store:
    """Jobs live in memory and in data/<id>/job.json, so a restart keeps finished reels."""

    def __init__(self, root: str):
        self.root = root
        self.jobs: dict[str, Job] = {}
        self.lock = threading.Lock()
        os.makedirs(root, exist_ok=True)
        for d in os.listdir(root):
            p = os.path.join(root, d, "job.json")
            if os.path.exists(p):
                try:
                    job = Job(**json.load(open(p)))
                    if job.status in ("queued", "working"):
                        job.status, job.error, job.message = "failed", "Server restarted", "Please try again"
                    self.jobs[job.id] = job
                except Exception:  # noqa: BLE001
                    pass

    def dir(self, job_id: str) -> str:
        return os.path.join(self.root, job_id)

    def save(self, job: Job) -> None:
        with self.lock:
            self.jobs[job.id] = job
            tmp = os.path.join(self.dir(job.id), "job.json.tmp")
            with open(tmp, "w") as f:
                json.dump(asdict(job), f)
            os.replace(tmp, os.path.join(self.dir(job.id), "job.json"))

    def sweep(self) -> None:
        cutoff = time.time() - KEEP_HOURS * 3600
        for job in list(self.jobs.values()):
            if job.created < cutoff and job.status in ("done", "failed"):
                shutil.rmtree(self.dir(job.id), ignore_errors=True)
                self.jobs.pop(job.id, None)


store = Store(DATA_DIR)
usage = Usage(os.path.join(DATA_DIR, "usage.json"))
pool = ThreadPoolExecutor(max_workers=WORKERS, thread_name_prefix="studio")

app = FastAPI(title="AtLast Reel Studio", version="1.0.0")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


def _auth(key: str | None) -> None:
    if API_KEY and key != API_KEY:
        raise HTTPException(401, "Missing or wrong X-Api-Key")


def _uid(authorization: str | None, x_device_id: str | None) -> str:
    return user_id(authorization, x_device_id)


def _job(job_id: str) -> Job:
    if not re.fullmatch(r"[0-9a-f-]{36}", job_id) or job_id not in store.jobs:
        raise HTTPException(404, "Reel not found")
    return store.jobs[job_id]


def _safe_name(name: str) -> str:
    base = os.path.basename(name or "file")
    return re.sub(r"[^A-Za-z0-9._ -]", "_", base)[:120] or "file"


async def _save_upload(up: UploadFile, dest: str, limit: int) -> int:
    size = 0
    with open(dest, "wb") as f:
        while chunk := await up.read(1024 * 1024):
            size += len(chunk)
            if size > limit:
                raise HTTPException(413, f"{up.filename} is larger than {MAX_FILE_MB} MB")
            f.write(chunk)
    return size


def _run(job: Job, req: ReelRequest) -> None:
    job.status = "working"
    store.save(job)
    last = [0.0]

    def progress(stage: str, p: float, msg: str, item: int | None = None, shot: int | None = None,
                 preview: str | None = None, light: str | None = None) -> None:
        job.stage, job.progress, job.message = stage, max(job.progress, round(p, 3)), msg
        if item is not None:
            job.current_item = item
        if preview and shot is not None:
            job.previews.append({"shot": shot, "item": item, "light": light})
            last[0] = -1  # always save when a preview lands
        if p - last[0] >= 0.01 or stage in ("done",):  # throttle disk writes
            last[0] = p
            store.save(job)

    try:
        res = make_reel(req, os.path.join(store.dir(job.id), "out"), progress)
        job.result = {"duration": res.duration, "summary": res.summary, "shots": res.shots,
                      "video": res.video, "poster": res.poster}
        job.status, job.progress, job.stage, job.message = "done", 1.0, "done", "Your reel is ready"
        # Originals stay until the job expires (REELS_KEEP_HOURS) so the user can remake without re-uploading.
    except ValueError as e:
        job.status, job.error, job.message = "failed", str(e), str(e)
    except Exception as e:  # noqa: BLE001
        log.exception("job %s failed", job.id)
        job.status, job.error, job.message = "failed", "Something went wrong while rendering", str(e)[:300]
    store.save(job)


@app.get("/api/health")
def health():
    from engine.color import hdr_method

    return {"ok": True, "queued": sum(j.status == "queued" for j in store.jobs.values()), "hdr": hdr_method()}


LEGAL_DIR = os.path.join(os.path.dirname(__file__), "legal")
SUPPORT_EMAIL = os.environ.get("SUPPORT_EMAIL", "support@atlast.app")
LEGAL_DATE = os.environ.get("LEGAL_DATE", "7 December 2026")


@app.get("/privacy", response_class=HTMLResponse, include_in_schema=False)
@app.get("/terms", response_class=HTMLResponse, include_in_schema=False)
@app.get("/support", response_class=HTMLResponse, include_in_schema=False)
def legal_page(request: Request):
    """Privacy policy, terms and support pages (the app and the store listings link here)."""
    name = request.url.path.strip("/")
    shell = open(os.path.join(LEGAL_DIR, "_page.html")).read()
    body = open(os.path.join(LEGAL_DIR, f"{name}.md.html")).read()
    html = shell.replace("{title}", name.capitalize()).replace("{body}", body)
    return html.replace("{email}", SUPPORT_EMAIL).replace("{date}", LEGAL_DATE)


@app.get("/api/me")
def me(authorization: str | None = Header(None), x_device_id: str | None = Header(None)):
    uid = _uid(authorization, x_device_id)
    return usage.summary(uid) | {"ai_provider": aigen.provider()}


ADMIN_TOKEN = os.environ.get("ADMIN_TOKEN", "")


@app.get("/api/admin/stats")
def admin_stats(x_admin_token: str | None = Header(None)):
    """The weekly numbers from the launch plan: active users, reels, AI pictures (and so AI cost)."""
    import hmac

    if not ADMIN_TOKEN or not x_admin_token or not hmac.compare_digest(x_admin_token, ADMIN_TOKEN):
        raise HTTPException(404, "Not found")
    s = usage.stats()
    jobs = [j for j in list(store.jobs.values()) if j.created > time.time() - 30 * 86400]
    portraits = [j for j in jobs if j.options.get("kind") == "portrait"]
    s["last_30_days"] = {"portraits": len(portraits),
                         "portraits_failed": sum(j.status == "failed" for j in portraits),
                         "reels": sum(j.options.get("kind") != "portrait" for j in jobs)}
    s["ai_provider"] = aigen.provider()
    s["est_ai_cost_usd_this_month"] = round(s["ai_pictures"] * float(os.environ.get("AI_COST_PER_PICTURE", 0.03)), 2)
    return s


@app.get("/api/recipes")
def recipes():
    return {"categories": CATEGORIES, "recipes": [r.public() for r in RECIPES.values()]}


SAMPLES_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "looks")


def _sample(look_id: str) -> str | None:
    path = os.path.join(SAMPLES_DIR, f"{look_id}.jpg")
    return path if os.path.exists(path) else None


@app.get("/api/looks")
def looks():
    """The 112 looks. sample_url is set for looks that have a sample picture (tool/make_look_samples.py)."""
    out = []
    for lk in LOOKS.values():
        d = lk.public()
        path = _sample(lk.id)
        d["sample_url"] = f"/api/looks/{lk.id}/sample?v={int(os.path.getmtime(path))}" if path else None
        out.append(d)
    return {"groups": [{"id": "men", "label": "Men"}, {"id": "women", "label": "Women"}, {"id": "kids", "label": "Kids"}],
            "provider": aigen.provider(), "looks": out}


@app.get("/api/looks/{look_id}/sample")
def look_sample(look_id: str):
    path = _sample(look_id) if look_id in LOOKS else None
    if not path:
        raise HTTPException(404, "No sample yet")
    return FileResponse(path, media_type="image/jpeg", headers={"Cache-Control": "public, max-age=86400"})


def _run_portrait(job: Job, selfie: str) -> None:
    job.status = "working"
    store.save(job)
    look = LOOKS[job.options["look"]]

    def progress(p: float, msg: str) -> None:
        job.progress, job.message, job.stage = max(job.progress, round(p, 3)), msg, "brewing"
        store.save(job)

    try:
        paths = aigen.generate(look, selfie, job.options["count"], os.path.join(store.dir(job.id), "out"), progress)
        job.result = {"images": paths, "selfie": os.path.join(store.dir(job.id), "out", "selfie.jpg"),
                      "provider": aigen.provider()}
        job.status, job.progress, job.stage, job.message = "done", 1.0, "done", "Fresh from the cauldron"
        usage.refund(job.owner, job.options.get("receipt") or {}, job.options["count"] - len(paths))
    except Exception as e:  # noqa: BLE001
        log.exception("portrait %s failed", job.id)
        job.status, job.error, job.message = "failed", str(e)[:200] or "Something went wrong", "Please try again"
        usage.refund(job.owner, job.options.get("receipt") or {}, job.options["count"])  # nothing was made
    finally:
        try:
            os.remove(selfie)  # the original upload is not kept; only the framed copy for "before"
        except OSError:
            pass
    store.save(job)


@app.post("/api/portraits", status_code=202)
async def create_portrait(
    selfie: UploadFile = File(...),
    look: str = Form(...),
    count: int = Form(4),
    consent: bool = Form(False, description="the photo is the user's own, or they are the child's parent/guardian"),
    x_api_key: str | None = Header(None),
    authorization: str | None = Header(None),
    x_device_id: str | None = Header(None),
):
    _auth(x_api_key)
    uid = _uid(authorization, x_device_id)
    if look not in LOOKS:
        raise HTTPException(400, "Unknown look")
    if not consent:
        raise HTTPException(400, "Please confirm this is your photo, or that you are the child's parent or guardian")
    if count not in (1, 4, 8):
        raise HTTPException(400, "count must be 1, 4 or 8")
    pro = usage.check(uid, "portraits", pro_item=LOOKS[look].pro or count > 4)
    if count > 4 and accounts.ENFORCE and accounts.plan_of(uid) != "studio":
        raise HTTPException(402, "8 versions at once is part of AtLast Studio")
    receipt = usage.reserve_pictures(uid, count)
    job = Job(id=str(uuid.uuid4()), created=time.time(), owner=uid, message="Heating the cauldron",
              options={"kind": "portrait", "look": look, "count": count, "pro": pro, "receipt": receipt})
    os.makedirs(store.dir(job.id), exist_ok=True)
    name = _safe_name(selfie.filename or "selfie.jpg")
    path = os.path.join(store.dir(job.id), "upload_" + name)
    try:
        await _save_upload(selfie, path, 25 * 1024 * 1024)
    except Exception:
        usage.refund(uid, receipt, count)
        raise
    store.save(job)
    pool.submit(_run_portrait, job, path)
    return {"id": job.id, "status": job.status}


@app.get("/api/portraits/{job_id}")
def get_portrait(job_id: str):
    job = _job(job_id)
    return JSONResponse(job.public(), headers={"Cache-Control": "no-store"})


@app.get("/api/portraits/{job_id}/image/{k}")
def portrait_image(job_id: str, k: int):
    job = _job(job_id)
    if job.status != "done" or not job.result or not (0 <= k < len(job.result["images"])):
        raise HTTPException(404, "Not ready")
    return FileResponse(job.result["images"][k], media_type="image/jpeg",
                        filename=f"AtLast_{job.options.get('look')}_{k + 1}.jpg")


@app.get("/api/portraits/{job_id}/selfie")
def portrait_selfie(job_id: str):
    job = _job(job_id)
    if not job.result:
        raise HTTPException(404, "Not ready")
    return FileResponse(job.result["selfie"], media_type="image/jpeg")


@app.get("/api/vibes")
def vibes():
    return [{"id": k, "bpm": VIBES[k].bpm, **VIBE_INFO[k]} for k in VIBES]


@app.post("/api/reels", status_code=202)
async def create_reel(
    files: list[UploadFile] = File(..., description="Photos and videos"),
    vibe: str = Form("energetic"),
    seconds: float = Form(30),
    title: str = Form(""),
    song: UploadFile | None = File(None),
    edit: str = Form("{}", description="JSON: light, look, brightness, contrast, saturation, warmth, "
                                       "denoise, stabilize, order (smart|manual), manual_order"),
    recipe: str = Form("", description="recipe id from /api/recipes: files fill its slots in order"),
    aspect: str = Form("9:16", description="9:16 | 4:5 | 1:1 | 16:9"),
    x_api_key: str | None = Header(None),
    authorization: str | None = Header(None),
    x_device_id: str | None = Header(None),
):
    _auth(x_api_key)
    uid = _uid(authorization, x_device_id)
    if recipe and recipe not in RECIPES:
        raise HTTPException(400, "Unknown recipe")
    if aspect not in ASPECTS:
        raise HTTPException(400, f"aspect must be one of {list(ASPECTS)}")
    if recipe:
        vibe = RECIPES[recipe].vibe
        seconds = RECIPES[recipe].seconds
    pro = usage.check(uid, "reels", pro_item=bool(recipe and RECIPES[recipe].pro), seconds=seconds, aspect=aspect)
    if vibe not in VIBES:
        raise HTTPException(400, f"vibe must be one of {list(VIBES)}")
    if not recipe and not (seconds == 0 or 8 <= seconds <= 90):
        raise HTTPException(400, "seconds must be 0 (auto) or between 8 and 90")
    if not files:
        raise HTTPException(400, "Add at least one photo or video")
    if len(files) > MAX_FILES:
        raise HTTPException(400, f"Up to {MAX_FILES} files per reel")

    try:
        edit_opts = EditOptions.from_dict(json.loads(edit or "{}"))
    except (ValueError, TypeError) as e:
        raise HTTPException(400, f"edit is not valid: {e}") from e
    job = Job(id=str(uuid.uuid4()), created=time.time(), owner=uid,
              options={"vibe": vibe, "seconds": seconds, "title": title.strip()[:40], "edit": edit_opts.to_dict(),
                       "aspect": aspect, "recipe": recipe or None, "watermark": not pro})
    in_dir = os.path.join(store.dir(job.id), "in")
    os.makedirs(in_dir, exist_ok=True)
    saved, total = [], 0
    try:
        for n, up in enumerate(files):
            name = _safe_name(up.filename)
            ext = os.path.splitext(name)[1].lower()
            if ext not in ALLOWED and not (up.content_type or "").startswith(("image/", "video/")):
                raise HTTPException(400, f"{name}: not a photo or video")
            dest = os.path.join(in_dir, f"{n:03d}_{name}")
            total += await _save_upload(up, dest, MAX_FILE_MB * 1024 * 1024)
            if total > MAX_TOTAL_MB * 1024 * 1024:
                raise HTTPException(413, f"Uploads are limited to {MAX_TOTAL_MB} MB per reel")
            saved.append((dest, name))
        song_path = None
        if song is not None and song.filename:
            sname = _safe_name(song.filename)
            if os.path.splitext(sname)[1].lower() not in AUDIO_EXT and not (song.content_type or "").startswith("audio/"):
                raise HTTPException(400, f"{sname}: not an audio file")
            song_path = os.path.join(in_dir, f"song_{sname}")
            await _save_upload(song, song_path, 60 * 1024 * 1024)
    except HTTPException:
        shutil.rmtree(store.dir(job.id), ignore_errors=True)
        raise

    job.options.update(files=saved, song=song_path)
    store.save(job)
    usage.add(uid, "reels")
    req = ReelRequest(saved, vibe, seconds, job.options["title"] or (None if not recipe else None), song_path, edit_opts,
                      aspect=aspect, recipe=recipe or None, watermark=not pro)
    if recipe and not title.strip():
        req.title = RECIPES[recipe].title
    pool.submit(_run, job, req)
    store.sweep()
    return {"id": job.id, "status": job.status}


@app.post("/api/reels/{job_id}/remix", status_code=202)
def remix_reel(job_id: str, body: dict = Body(default_factory=dict), x_api_key: str | None = Header(None),
               authorization: str | None = Header(None), x_device_id: str | None = Header(None)):
    """Make a new version from the same uploads with different choices. No re-upload needed.
    Body (all optional): vibe, seconds, title, use_song (bool), edit (same fields as on create),
    aspect, recipe ("" to drop the recipe)."""
    _auth(x_api_key)
    uid = _uid(authorization, x_device_id)
    parent = _job(job_id)
    return _remake(parent, body, uid)


@app.post("/api/reels/{job_id}/export", status_code=202)
def export_reel(job_id: str, body: dict = Body(...), x_api_key: str | None = Header(None),
                authorization: str | None = Header(None), x_device_id: str | None = Header(None)):
    """The same reel re-framed for another app: body {"aspect": "4:5" | "1:1" | "16:9" | "9:16"}.
    Faces and the subject stay in frame; wide shots get a blurred fill instead of a hard crop."""
    _auth(x_api_key)
    uid = _uid(authorization, x_device_id)
    parent = _job(job_id)
    aspect = body.get("aspect")
    if aspect not in ASPECTS:
        raise HTTPException(400, f"aspect must be one of {list(ASPECTS)}")
    usage.check(uid, "exports", aspect=aspect) if aspect not in ("9:16",) else None
    return _remake(parent, {"aspect": aspect}, uid)


def _remake(parent: Job, body: dict, uid: str) -> dict:
    files = parent.options.get("files") or []
    if not files or not all(os.path.exists(p) for p, _ in files):
        raise HTTPException(410, "The original photos and videos have expired. Please start a new reel.")
    vibe = body.get("vibe", parent.options.get("vibe", "energetic"))
    if vibe not in VIBES:
        raise HTTPException(400, f"vibe must be one of {list(VIBES)}")
    seconds = float(body.get("seconds", parent.options.get("seconds", 30)))
    recipe = body.get("recipe", parent.options.get("recipe")) or None
    if not recipe and not (seconds == 0 or 8 <= seconds <= 90):
        raise HTTPException(400, "seconds must be 0 (auto) or between 8 and 90")
    title = str(body.get("title", parent.options.get("title", "")))[:40].strip()
    song = parent.options.get("song") if body.get("use_song", True) else None
    edit_opts = EditOptions.from_dict(body.get("edit", parent.options.get("edit")))
    aspect = body.get("aspect", parent.options.get("aspect", "9:16"))
    if aspect not in ASPECTS:
        raise HTTPException(400, f"aspect must be one of {list(ASPECTS)}")
    recipe = body.get("recipe", parent.options.get("recipe")) or None
    if recipe and recipe not in RECIPES:
        raise HTTPException(400, "Unknown recipe")
    pro = usage.check(uid, "remix", aspect=aspect, seconds=seconds,
                      pro_item=bool(recipe and RECIPES[recipe].pro)) if aspect != "9:16" or seconds > 30 else \
        parent.options.get("watermark") is False
    job = Job(id=str(uuid.uuid4()), created=time.time(), owner=uid,
              options={"vibe": vibe, "seconds": seconds, "title": title, "edit": edit_opts.to_dict(),
                       "files": files, "song": song, "parent": parent.id, "aspect": aspect, "recipe": recipe,
                       "watermark": not pro})
    os.makedirs(store.dir(job.id), exist_ok=True)
    store.save(job)
    pool.submit(_run, job, ReelRequest([tuple(f) for f in files], vibe, seconds, title or None, song, edit_opts,
                                       aspect=aspect, recipe=recipe, watermark=not pro))
    return {"id": job.id, "status": job.status}


@app.get("/api/reels/{job_id}")
def get_reel(job_id: str, x_api_key: str | None = Header(None)):
    _auth(x_api_key)
    job = _job(job_id)
    data = job.public()
    if data.get("result"):
        data["result"].pop("video", None)
        data["result"].pop("poster", None)
    if job.status == "queued":
        ahead = sum(1 for j in store.jobs.values() if j.status in ("queued", "working") and j.created < job.created)
        data["message"] = "Starting now" if ahead == 0 else f"{ahead} reel{'s' if ahead > 1 else ''} ahead of you"
    return JSONResponse(data, headers={"Cache-Control": "no-store"})


def _result_file(job_id: str, key: str) -> str:
    job = _job(job_id)
    if job.status != "done" or not job.result:
        raise HTTPException(409, "Reel is not ready yet")
    return job.result[key]


@app.get("/api/reels/{job_id}/video")
def reel_video(job_id: str, request: Request):
    # Video links are opened by players that cannot send headers, so they rely on the
    # unguessable id. Put a CDN with signed URLs in front for production.
    return FileResponse(_result_file(job_id, "video"), media_type="video/mp4",
                        filename=f"AtLast_reel_{job_id[:8]}.mp4", content_disposition_type="inline")


@app.get("/api/reels/{job_id}/preview/{shot}")
def reel_preview(job_id: str, shot: int):
    job = _job(job_id)
    path = os.path.join(store.dir(job.id), "out", "previews", f"{shot}.jpg")
    if not os.path.exists(path):
        raise HTTPException(404, "No preview for that shot yet")
    return FileResponse(path, media_type="image/jpeg", headers={"Cache-Control": "max-age=3600"})


@app.get("/api/reels/{job_id}/poster")
def reel_poster(job_id: str):
    return FileResponse(_result_file(job_id, "poster"), media_type="image/jpeg")


@app.delete("/api/reels/{job_id}", status_code=204)
def delete_reel(job_id: str, x_api_key: str | None = Header(None)):
    _auth(x_api_key)
    job = _job(job_id)
    if job.status in ("queued", "working"):
        raise HTTPException(409, "Reel is still being made")
    shutil.rmtree(store.dir(job.id), ignore_errors=True)
    store.jobs.pop(job.id, None)

