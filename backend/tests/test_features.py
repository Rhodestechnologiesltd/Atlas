"""Recipes, sizes, AI looks and plan limits.

    pytest -q tests/test_features.py      (renders real reels and portraits: a few minutes)
"""
import json
import os
import subprocess
import time

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from tests.test_api import DATA, _probe, client  # noqa: F401  (shares the temp data dir and app)
from tests.make_samples import main as make_samples

HDR = {"X-Device-Id": "test-device"}


@pytest.fixture(scope="module")
def samples():
    return make_samples(os.path.join(DATA, "_samples2"))


def _wait(url: str, timeout: float = 900) -> dict:
    t0 = time.time()
    while time.time() - t0 < timeout:
        r = client.get(url).json()
        if r["status"] in ("done", "failed"):
            return r
        time.sleep(0.5)
    raise TimeoutError


def _upload(paths):
    return [("files", (os.path.basename(p), open(p, "rb"), "video/mp4" if p.endswith(".mp4") else "image/jpeg"))
            for p in paths]


def test_catalogs():
    r = client.get("/api/recipes").json()
    assert len(r["recipes"]) == 58 and "Travel" in r["categories"]
    assert all(rec["seconds"] > 5 and len(rec["beats"]) == rec["clips"] for rec in r["recipes"])
    looks = client.get("/api/looks").json()
    assert len(looks["looks"]) == 112
    assert sorted({lk["group"] for lk in looks["looks"]}) == ["kids", "men", "women"]
    assert all("prompt" not in lk for lk in looks["looks"])  # prompts stay on the server
    assert looks["provider"] in ("local", "replicate")
    me = client.get("/api/me", headers=HDR).json()
    assert me["user"] == "dev:test-device" and "reels" in me


def test_recipe_reel_and_export(samples):
    photos = [p for p in samples if p.endswith(".jpg")][:5] + [samples[-1]]
    r = client.post("/api/reels", headers=HDR, data={"recipe": "island-hopper"}, files=_upload(photos))
    assert r.status_code == 202, r.text
    job = _wait(f"/api/reels/{r.json()['id']}")
    assert job["status"] == "done", job
    assert job["settings"]["recipe"] == "island-hopper" and job["settings"]["aspect"] == "9:16"
    assert job["result"]["summary"]["recipe"] == "island-hopper"
    # Every file used once, in the order given (slots).
    assert [s["order"] for s in job["result"]["shots"]] == list(range(6))
    v = client.get(job["result"]["video_url"])
    path = os.path.join(DATA, "recipe.mp4")
    open(path, "wb").write(v.content)
    st = next(s for s in _probe(path)["streams"] if s["codec_type"] == "video")
    assert (st["width"], st["height"]) == (1080, 1920)

    # Same reel, square, for an Instagram post.
    e = client.post(f"/api/reels/{job['id']}/export", headers=HDR, json={"aspect": "1:1"})
    assert e.status_code == 202, e.text
    sq = _wait(f"/api/reels/{e.json()['id']}")
    assert sq["status"] == "done", sq
    assert sq["settings"]["aspect"] == "1:1" and sq["settings"]["parent"] == job["id"]
    path = os.path.join(DATA, "square.mp4")
    open(path, "wb").write(client.get(sq["result"]["video_url"]).content)
    st = next(s for s in _probe(path)["streams"] if s["codec_type"] == "video")
    assert (st["width"], st["height"]) == (1080, 1080)
    assert client.post(f"/api/reels/{job['id']}/export", headers=HDR, json={"aspect": "3:2"}).status_code == 400


def test_landscape_reel(samples):
    r = client.post("/api/reels", headers=HDR, data={"vibe": "chill", "seconds": "10", "aspect": "16:9", "title": "Wide"},
                    files=_upload(samples[:4]))
    job = _wait(f"/api/reels/{r.json()['id']}")
    assert job["status"] == "done", job
    path = os.path.join(DATA, "wide.mp4")
    open(path, "wb").write(client.get(job["result"]["video_url"]).content)
    st = next(s for s in _probe(path)["streams"] if s["codec_type"] == "video")
    assert (st["width"], st["height"]) == (1920, 1080)


def test_portrait_local(samples, tmp_path):
    selfie = tmp_path / "selfie.jpg"
    Image.open(samples[0]).save(selfie)
    bad = client.post("/api/portraits", headers=HDR, data={"look": "men-royal-portrait", "count": 4},
                      files={"selfie": ("s.jpg", open(selfie, "rb"), "image/jpeg")})
    assert bad.status_code == 400  # consent is required
    r = client.post("/api/portraits", headers=HDR, data={"look": "men-golden-hour-hero", "count": 1, "consent": "true"},
                    files={"selfie": ("s.jpg", open(selfie, "rb"), "image/jpeg")})
    assert r.status_code == 202, r.text
    job = _wait(f"/api/portraits/{r.json()['id']}", timeout=600)
    assert job["status"] == "done", job
    assert job["kind"] == "portrait" and len(job["result"]["images"]) == 1
    img = client.get(job["result"]["images"][0])
    assert img.status_code == 200 and img.headers["content-type"] == "image/jpeg"
    assert client.get(job["result"]["selfie_url"]).status_code == 200


def test_free_plan_limits(monkeypatch, samples):
    from app import accounts

    monkeypatch.setattr(accounts, "ENFORCE", True)
    monkeypatch.setattr(accounts, "REVENUECAT_SECRET", "")
    hdr = {"X-Device-Id": "free-user"}
    assert client.get("/api/me", headers=hdr).json()["pro"] is False
    # Pro recipe, long reel, other sizes: blocked with 402 (the app shows the paywall).
    assert client.post("/api/reels", headers=hdr, data={"recipe": "deep-blue"}, files=_upload(samples[:2])).status_code == 402
    assert client.post("/api/reels", headers=hdr, data={"seconds": "60"}, files=_upload(samples[:2])).status_code == 402
    assert client.post("/api/reels", headers=hdr, data={"aspect": "1:1"}, files=_upload(samples[:2])).status_code == 402
    # Monthly allowance.
    from app.main import usage

    for _ in range(3):
        usage.add("dev:free-user", "reels")
    r = client.post("/api/reels", headers=hdr, data={"seconds": "10"}, files=_upload(samples[:2]))
    assert r.status_code == 402 and "free reels" in r.json()["detail"]


def test_ai_picture_allowance_and_packs(monkeypatch, tmp_path):
    """Free 4 / Pro 100 / Studio 500 pictures a month; packs top up after the allowance; failures refund."""
    import pytest
    from fastapi import HTTPException

    from app import accounts

    monkeypatch.setattr(accounts, "ENFORCE", True)
    state = {"plan": "free", "pack_total": 0}
    monkeypatch.setattr(accounts, "store_state", lambda uid, fresh=False: dict(state))
    u = accounts.Usage(str(tmp_path / "usage.json"))

    r = u.reserve_pictures("a", 4)
    assert r == {"month": u.month(), "from_month": 4, "from_pack": 0}
    with pytest.raises(HTTPException) as e:
        u.reserve_pictures("a", 1)
    assert e.value.status_code == 402 and "Go Pro" in e.value.detail
    u.refund("a", r, 3)  # three versions failed: given back
    assert u.pictures("a")["left"] == 3

    state.update(plan="pro", pack_total=20)
    assert u.pictures("a") == {"used": 1, "limit": 100, "left": 99, "packs_left": 20}
    u.reserve_pictures("a", 96)
    r = u.reserve_pictures("a", 8)  # 3 from the month, 5 from the pack
    assert (r["from_month"], r["from_pack"]) == (3, 5)
    assert u.pictures("a")["packs_left"] == 15
    u.refund("a", r, 8)
    assert u.pictures("a")["packs_left"] == 20 and u.pictures("a")["left"] == 3
    with pytest.raises(HTTPException) as e:
        u.reserve_pictures("a", 24)
    assert "23 AI pictures left" in e.value.detail

    state.update(plan="studio")
    assert u.summary("a")["ai_images"]["limit"] == 500 and u.summary("a")["plan"] == "studio"
    assert u.stats()["ai_pictures"] == 97
