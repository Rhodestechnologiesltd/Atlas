"""Makes one AI sample picture for each of the AI looks, so people can see what a look gives
before they add their selfie. Run once on your Mac (it needs the internet and a Replicate token):

    cd ~/Downloads/AtLast/reel/backend
    export OPENAI_API_KEY=sk-...          # or: export REPLICATE_API_TOKEN=r8_...
    .venv/bin/python tool/make_look_samples.py            # all looks (skips ones already made)
    .venv/bin/python tool/make_look_samples.py --only men-royal-portrait --redo

Pictures go to assets/looks/<look id>.jpg; the studio serves them and the app shows them at once.
The people in the samples are fictional (made up by the model), with a mix of ages and backgrounds.
Works with OPENAI_API_KEY (GPT Image, picked first when set) or REPLICATE_API_TOKEN (flux-1.1-pro).
Either costs a few US dollars for all 100 pictures.
"""
from __future__ import annotations

import argparse
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from engine.looks import LOOKS  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "looks")
MODEL = os.environ.get("REPLICATE_SAMPLE_MODEL", "black-forest-labs/flux-1.1-pro")

# Fictional models, varied so every user can see someone like them.
PEOPLE = {
    "men": ["a man in his late twenties with warm brown skin and short curly hair",
            "an East Asian man in his thirties with neat black hair",
            "a Black man in his twenties with a short fade haircut",
            "a man in his forties with fair skin and a trimmed beard",
            "a South Asian man in his thirties with wavy hair and light stubble",
            "a Latino man in his twenties with a friendly smile"],
    "women": ["a woman in her twenties with brown skin and long curly hair",
              "an East Asian woman in her thirties with a sleek bob",
              "a Black woman in her twenties with natural coily hair",
              "a woman in her forties with fair skin and auburn hair",
              "a South Asian woman in her twenties with long dark hair",
              "a Latina woman in her thirties with wavy brown hair"],
    "kids": ["a cheerful seven-year-old girl with curly hair",
             "a smiling eight-year-old boy with short dark hair",
             "a happy six-year-old girl with braids",
             "a curious nine-year-old boy with freckles"],
}


def prompt_for(look, k: int) -> str:
    who = PEOPLE[look.group][k % len(PEOPLE[look.group])]
    extra = " Wholesome, age-appropriate, fully clothed." if look.group == "kids" else ""
    return (f"Portrait of {who}, shown as {look.scene}. Head and shoulders, facing the camera, "
            f"natural realistic face, beautiful cinematic lighting, high detail, sharp focus, vertical 3:4.{extra}")


class Throttled(Exception):
    def __init__(self, wait: float):
        super().__init__(f"throttled, waiting {wait:.0f} s")
        self.wait = wait


def call(token: str, prompt: str, seed: int) -> Image.Image:
    headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json", "Prefer": "wait=60",
               "User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"}
    body = json.dumps({"input": {"prompt": prompt, "aspect_ratio": "3:4", "output_format": "jpg",
                                 "output_quality": 90, "seed": seed, "safety_tolerance": 2}}).encode()
    req = urllib.request.Request(f"https://api.replicate.com/v1/models/{MODEL}/predictions", body, headers)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            pred = json.loads(r.read())
    except urllib.error.HTTPError as e:  # show Replicate's own reason (billing, permissions, ...)
        detail = e.read().decode(errors='replace')[:300]
        if e.code == 429:  # throttled: wait as long as Replicate asks, then try again
            try:
                wait = float(json.loads(detail).get("retry_after", 10))
            except Exception:  # noqa: BLE001
                wait = 10.0
            raise Throttled(wait) from None
        raise RuntimeError(f"HTTP {e.code}: {detail}") from None
    t0 = time.time()
    while pred.get("status") not in ("succeeded", "failed", "canceled"):
        if time.time() - t0 > 240:
            raise RuntimeError("timed out")
        time.sleep(2)
        with urllib.request.urlopen(urllib.request.Request(pred["urls"]["get"], headers=headers), timeout=60) as r:
            pred = json.loads(r.read())
    if pred["status"] != "succeeded":
        raise RuntimeError(pred.get("error") or pred["status"])
    out = pred["output"]
    url = out[0] if isinstance(out, list) else out
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"}), timeout=60) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGB")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", nargs="*", help="look ids to make")
    ap.add_argument("--redo", action="store_true", help="remake pictures that already exist")
    ap.add_argument("--dry-run", action="store_true", help="print the prompts, call nothing")
    args = ap.parse_args()
    token = os.environ.get("REPLICATE_API_TOKEN", "")
    use_openai = bool(os.environ.get("OPENAI_API_KEY"))
    if not token and not use_openai and not args.dry_run:
        sys.exit("Set OPENAI_API_KEY (https://platform.openai.com/api-keys) or REPLICATE_API_TOKEN first.")
    os.makedirs(OUT, exist_ok=True)
    counters = {"men": 0, "women": 0, "kids": 0}
    jobs = []
    for look in LOOKS.values():
        k = counters[look.group]
        counters[look.group] += 1
        if args.only and look.id not in args.only:
            continue
        path = os.path.join(OUT, f"{look.id}.jpg")
        if os.path.exists(path) and not args.redo:
            continue
        jobs.append((look, prompt_for(look, k), 1000 + k, path))
    print(f"{len(jobs)} pictures to make with {'OpenAI' if use_openai else MODEL}")
    if args.dry_run:
        for look, p, _, _ in jobs[:6]:
            print(f"- {look.id}: {p}")
        return

    def run(job):
        look, prompt, seed, path = job
        attempt = 0
        throttles = 0
        while attempt < 3:
            try:
                if use_openai:
                    from engine import openai_images

                    img = openai_images.generate(prompt)
                else:
                    img = call(token, prompt, seed + attempt)
                img.thumbnail((600, 800))
                img.save(path, quality=86, optimize=True)
                return f"ok   {look.id}"
            except Throttled as t:  # low-credit accounts: a few pictures a minute; just wait our turn
                throttles += 1
                if throttles > 40:
                    return f"FAIL {look.id}: still throttled, run again later"
                time.sleep(t.wait + 1)
            except Exception as e:  # noqa: BLE001
                err = e
                attempt += 1
                time.sleep(3)
        return f"FAIL {look.id}: {err}"

    if jobs:  # try one first, so a token or billing problem shows once instead of 100 times
        first = run(jobs[0])
        print(f"[1/{len(jobs)}] {first}", flush=True)
        if first.startswith("FAIL"):
            sys.exit("Stopped: fix the problem above, then run again.")
    with ThreadPoolExecutor(int(os.environ.get("SAMPLE_WORKERS", 2))) as pool:
        for i, msg in enumerate(pool.map(run, jobs[1:]), 2):
            print(f"[{i}/{len(jobs)}] {msg}", flush=True)
    print("Done. Restart nothing: the studio serves the new pictures straight away.")


if __name__ == "__main__":
    main()
