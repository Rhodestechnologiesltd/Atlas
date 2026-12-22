"""End-to-end: upload sample media through the API, wait for the reel, check the MP4.

    pytest -q        (takes ~1 minute: it really renders a reel)
"""
import json
import os
import subprocess
import tempfile
import time

import pytest

DATA = tempfile.mkdtemp(prefix="reels-test-")
os.environ["REELS_DATA"] = DATA

from fastapi.testclient import TestClient  # noqa: E402

from app.main import app  # noqa: E402
from engine import music  # noqa: E402
from tests.make_samples import main as make_samples  # noqa: E402

client = TestClient(app)


@pytest.fixture(scope="module")
def samples():
    return make_samples(os.path.join(DATA, "_samples"))


def _wait(job_id: str, timeout: float = 600) -> dict:
    t0 = time.time()
    seen = []
    while time.time() - t0 < timeout:
        r = client.get(f"/api/reels/{job_id}").json()
        seen.append(r["progress"])
        if r["status"] in ("done", "failed"):
            assert seen == sorted(seen), "progress must never go backwards"
            return r
        time.sleep(0.5)
    raise TimeoutError


def _probe(path: str) -> dict:
    return json.loads(subprocess.run(["ffprobe", "-v", "error", "-print_format", "json", "-show_streams",
                                      "-show_format", path], capture_output=True, check=True).stdout)


def test_vibes():
    ids = [v["id"] for v in client.get("/api/vibes").json()]
    assert ids == ["energetic", "chill", "cinematic"]


def test_rejects_bad_input():
    r = client.post("/api/reels", files=[("files", ("notes.txt", b"hello", "text/plain"))])
    assert r.status_code == 400
    r = client.post("/api/reels", data={"vibe": "polka"}, files=[("files", ("a.jpg", b"x", "image/jpeg"))])
    assert r.status_code == 400
    assert client.get("/api/reels/00000000-0000-0000-0000-000000000000").status_code == 404


def test_full_reel(samples):
    files = [("files", (os.path.basename(p), open(p, "rb"), "application/octet-stream")) for p in samples]
    r = client.post("/api/reels", data={"vibe": "energetic", "seconds": "15", "title": "Summer '26"}, files=files)
    assert r.status_code == 202, r.text
    job = _wait(r.json()["id"])
    assert job["status"] == "done", job
    res = job["result"]
    s = res["summary"]
    assert s["uploaded"] == len(samples)
    assert s["duplicates_removed"] >= 1  # the retake of the sunset
    assert abs(res["duration"] - 15.5) < 1.0  # snapped to whole bars at 124 BPM

    # Every cut lands on a beat.
    beat = 60 / s["bpm"]
    for shot in res["shots"]:
        assert abs(shot["start"] / beat - round(shot["start"] / beat)) < 1e-3

    v = client.get(res["video_url"])
    assert v.status_code == 200 and v.headers["content-type"] == "video/mp4"
    out = os.path.join(DATA, "check.mp4")
    open(out, "wb").write(v.content)
    info = _probe(out)
    video = next(st for st in info["streams"] if st["codec_type"] == "video")
    assert (video["width"], video["height"]) == (1080, 1920)
    assert any(st["codec_type"] == "audio" for st in info["streams"])
    # Standard colour, never inherited HDR tags (those made phones over-saturate the reel).
    assert (video.get("color_primaries"), video.get("color_transfer")) == ("bt709", "bt709")
    # A live preview for every shot, for the app's progress screen.
    assert len(job["previews"]) == len(res["shots"])
    assert client.get(f"/api/reels/{job['id']}/preview/0").headers["content-type"] == "image/jpeg"
    assert abs(float(info["format"]["duration"]) - res["duration"]) < 0.2

    # Range requests let phone players stream and seek.
    part = client.get(res["video_url"], headers={"Range": "bytes=0-1023"})
    assert part.status_code == 206 and len(part.content) == 1024
    assert client.get(res["poster_url"]).headers["content-type"] == "image/jpeg"

    # Time of day: the dark city photo is treated as night, the sunset as golden hour.
    assert s["lighting"]["night"] >= 1 and s["lighting"]["golden"] >= 1

    # Remix: same uploads, the user's own order (3 items), a look and sliders. No re-upload.
    r = client.post(f"/api/reels/{job['id']}/remix", json={
        "vibe": "chill", "seconds": 12, "title": "",
        "edit": {"order": "manual", "manual_order": [5, 0, 3], "look": "film", "brightness": 0.3, "warmth": 0.5,
                 "light": "bright", "per_item": {"0": {"brightness": -0.5, "light": "natural"}}}})
    assert r.status_code == 202, r.text
    remix = _wait(r.json()["id"])
    assert remix["status"] == "done", remix
    assert [sh["order"] for sh in remix["result"]["shots"]][:3] == [5, 0, 3]
    assert remix["result"]["summary"]["left_out"] == len(samples) - 3
    assert remix["settings"]["edit"]["look"] == "film"


def test_own_song(samples, tmp_path):
    song = tmp_path / "my_song.wav"
    music.generate("chill", 40, str(song))  # stands in for the user's song: 88 BPM
    photos = [p for p in samples if p.endswith(".jpg")][:4]
    files = [("files", (os.path.basename(p), open(p, "rb"), "image/jpeg")) for p in photos]
    files.append(("song", ("my_song.wav", open(song, "rb"), "audio/wav")))
    r = client.post("/api/reels", data={"vibe": "chill", "seconds": "12"}, files=files)
    job = _wait(r.json()["id"])
    assert job["status"] == "done", job
    assert job["result"]["summary"]["music"] == "upload"
    # Remix keeps the user's song by default.
    r = client.post(f"/api/reels/{job['id']}/remix", json={"edit": {"look": "bw"}})
    again = _wait(r.json()["id"])
    assert again["status"] == "done" and again["result"]["summary"]["music"] == "upload"
    assert abs(job["result"]["summary"]["bpm"] - 88) < 1


def test_edit_options_parse():
    from engine.edits import EditOptions, apply
    from engine.analyze import Grade

    o = EditOptions.from_dict({"look": "bw", "brightness": 5, "order": "manual", "manual_order": []})
    assert o.brightness == 1.0 and o.order == "smart"  # clamped; manual without an order falls back
    g = apply(Grade(gamma=1.2, saturation=1.1), o)
    assert g.saturation == 0.0 and g.gamma > 1.2
    natural = apply(Grade(gamma=1.4, light="night", denoise=0.6), EditOptions.from_dict({"light": "natural"}))
    assert natural.gamma == 1.0 and natural.denoise == 0.6
    # Per-item tweaks add to the reel-wide ones and can switch the light style for one photo.
    o = EditOptions.from_dict({"brightness": 0.5, "per_item": {"2": {"brightness": 0.8, "light": "moody"}}})
    it = o.for_item(2)
    assert it.brightness == 1.0 and it.light == "moody" and o.for_item(3).brightness == 0.5
