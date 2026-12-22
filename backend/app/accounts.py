"""Who is calling, what plan they are on, and how much of the free plan they have used.

Identity
  FIREBASE_PROJECT_ID set: the app sends "Authorization: Bearer <Firebase ID token>"; it is verified
  against Google's public keys and the Firebase uid is the user id.
  Otherwise (development): the app's "X-Device-Id" header is the user id.

Plans (strategy of Dec 2026)
  free    4 AI pictures a month, 3 watermarked reels (9:16, up to 30 s)
  pro     100 AI pictures a month, unlimited reels, every size, no watermark, all looks and recipes
  studio  500 AI pictures a month, everything in Pro
  packs   one-off purchases that add pictures (e.g. atlast_pack_20 = 20 pictures); used after the
          monthly allowance runs out and never expire
  REVENUECAT_SECRET_KEY set: the plan comes from RevenueCat entitlements "studio" / "pro" and pack
  purchases from its non-subscription transactions (app_user_id = the Firebase uid).
  ENFORCE_LIMITS=0 (the default in development): everyone is on Studio, nothing is blocked.
"""
from __future__ import annotations

import json
import os
import threading
import time
import urllib.request
from datetime import datetime, timezone

from fastapi import HTTPException

FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "")
REVENUECAT_SECRET = os.environ.get("REVENUECAT_SECRET_KEY", "")
ENFORCE = os.environ.get("ENFORCE_LIMITS", "0") == "1"
PLANS = ("free", "pro", "studio")
AI_LIMITS = {"free": int(os.environ.get("FREE_AI_PICTURES", 4)),
             "pro": int(os.environ.get("PRO_AI_PICTURES", 100)),
             "studio": int(os.environ.get("STUDIO_AI_PICTURES", 500))}
FREE_REELS = int(os.environ.get("FREE_REELS_PER_MONTH", 3))
# product id -> pictures, e.g. "atlast_pack_20:20,atlast_pack_60:60"
PACKS = {k: int(v) for k, v in (x.split(":") for x in
         os.environ.get("PACK_PRODUCTS", "atlast_pack_20:20,atlast_pack_60:60").split(",") if ":" in x)}
FREE_MAX_SECONDS = 30
FREE_ASPECTS = {"9:16"}
UA = "AtLast-Studio/2.0 (+https://atlast.app)"

_certs: dict = {"at": 0.0, "keys": {}}
_rc_cache: dict[str, tuple[float, dict]] = {}
_lock = threading.Lock()


def _firebase_uid(token: str) -> str:
    import jwt  # PyJWT[crypto]

    if time.time() - _certs["at"] > 3600:
        url = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"
        with urllib.request.urlopen(url, timeout=10) as r:
            _certs["keys"], _certs["at"] = json.loads(r.read()), time.time()
    kid = jwt.get_unverified_header(token).get("kid")
    cert = _certs["keys"].get(kid)
    if not cert:
        raise HTTPException(401, "Please sign in again")
    claims = jwt.decode(token, cert, algorithms=["RS256"], audience=FIREBASE_PROJECT_ID,
                        issuer=f"https://securetoken.google.com/{FIREBASE_PROJECT_ID}")
    return claims["sub"]


def user_id(authorization: str | None, device_id: str | None) -> str:
    if FIREBASE_PROJECT_ID:
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(401, "Please sign in")
        try:
            return _firebase_uid(authorization.split(" ", 1)[1])
        except HTTPException:
            raise
        except Exception as e:  # noqa: BLE001
            raise HTTPException(401, "Please sign in again") from e
    return "dev:" + (device_id or "anonymous")[:64]


def _active(ent: dict | None) -> bool:
    if not ent:
        return False
    exp = ent.get("expires_date")
    return exp is None or datetime.fromisoformat(exp.replace("Z", "+00:00")) > datetime.now(timezone.utc)


def store_state(uid: str, fresh: bool = False) -> dict:
    """{"plan": free|pro|studio, "pack_total": pictures bought in packs, ever}."""
    if not ENFORCE:
        return {"plan": "studio", "pack_total": 0}
    if not REVENUECAT_SECRET:
        return {"plan": "free", "pack_total": 0}
    hit = _rc_cache.get(uid)
    if hit and not fresh and time.time() - hit[0] < 120:
        return hit[1]
    try:
        req = urllib.request.Request(f"https://api.revenuecat.com/v1/subscribers/{urllib.request.quote(uid)}",
                                     headers={"Authorization": f"Bearer {REVENUECAT_SECRET}", "User-Agent": UA})
        with urllib.request.urlopen(req, timeout=10) as r:
            sub = json.loads(r.read())["subscriber"]
        ents = sub.get("entitlements", {})
        plan = "studio" if _active(ents.get("studio")) else "pro" if _active(ents.get("pro")) else "free"
        packs = sum(PACKS.get(pid, 0) * len(txs) for pid, txs in (sub.get("non_subscriptions") or {}).items())
        state = {"plan": plan, "pack_total": packs}
    except Exception:  # noqa: BLE001 - if RevenueCat is unreachable, fall back to the last answer
        state = hit[1] if hit else {"plan": "free", "pack_total": 0}
    _rc_cache[uid] = (time.time(), state)
    return state


def plan_of(uid: str) -> str:
    return store_state(uid)["plan"]


def is_pro(uid: str) -> bool:
    return plan_of(uid) != "free"


class Usage:
    def __init__(self, path: str):
        self.path = path
        self.data: dict = json.load(open(path)) if os.path.exists(path) else {}

    @staticmethod
    def month() -> str:
        return datetime.now(timezone.utc).strftime("%Y-%m")

    def used(self, uid: str, kind: str) -> int:
        return self.data.get(uid, {}).get(self.month(), {}).get(kind, 0)

    def _save(self) -> None:
        tmp = self.path + ".tmp"
        json.dump(self.data, open(tmp, "w"))
        os.replace(tmp, self.path)

    def add(self, uid: str, kind: str, n: int = 1) -> None:
        with _lock:
            m = self.data.setdefault(uid, {}).setdefault(self.month(), {})
            m[kind] = m.get(kind, 0) + n
            self._save()

    def packs_left(self, uid: str, state: dict | None = None) -> int:
        state = state or store_state(uid)
        return max(0, state["pack_total"] - self.data.get(uid, {}).get("packs_used", 0))

    def pictures(self, uid: str) -> dict:
        state = store_state(uid)
        limit = AI_LIMITS[state["plan"]]
        used = self.used(uid, "ai_images")
        return {"used": used, "limit": limit, "left": max(0, limit - used),
                "packs_left": self.packs_left(uid, state)}

    def reserve_pictures(self, uid: str, n: int) -> dict:
        """Take n AI pictures from this month's allowance, then from packs. Raises 402 when short.
        Returns a receipt for refund()."""
        state = store_state(uid, fresh=True) if ENFORCE else store_state(uid)
        with _lock:
            limit = AI_LIMITS[state["plan"]]
            m = self.data.setdefault(uid, {}).setdefault(self.month(), {})
            month_left = max(0, limit - m.get("ai_images", 0)) if ENFORCE else n
            from_month = min(n, month_left)
            from_pack = n - from_month
            if from_pack > self.packs_left(uid, state):
                left = month_left + self.packs_left(uid, state)
                who = {"free": "free", "pro": "Pro", "studio": "Studio"}[state["plan"]]
                if left:
                    raise HTTPException(402, f"You have {left} AI picture{'s' if left != 1 else ''} left. "
                                             "Choose fewer versions, or add a pack.")
                raise HTTPException(402, f"You've used your {limit} {who} AI pictures this month. "
                                         + ("Go Pro for 100 a month." if state["plan"] == "free" else
                                            "Add a picture pack or upgrade to Studio."))
            m["ai_images"] = m.get("ai_images", 0) + from_month
            if from_pack:
                self.data[uid]["packs_used"] = self.data[uid].get("packs_used", 0) + from_pack
            self._save()
        return {"month": self.month(), "from_month": from_month, "from_pack": from_pack}

    def refund(self, uid: str, receipt: dict, unused: int) -> None:
        """Give back pictures that were reserved but not made (failures). Packs first."""
        if unused <= 0:
            return
        with _lock:
            u = self.data.setdefault(uid, {})
            back_pack = min(unused, receipt.get("from_pack", 0))
            if back_pack:
                u["packs_used"] = max(0, u.get("packs_used", 0) - back_pack)
            back_month = min(unused - back_pack, receipt.get("from_month", 0))
            m = u.setdefault(receipt.get("month", self.month()), {})
            m["ai_images"] = max(0, m.get("ai_images", 0) - back_month)
            self._save()

    def summary(self, uid: str) -> dict:
        plan = plan_of(uid)
        pics = self.pictures(uid)
        reel_limit = FREE_REELS if plan == "free" else None
        return {"user": uid, "plan": plan, "pro": plan != "free", "enforced": ENFORCE,
                "reels": {"used": self.used(uid, "reels"), "limit": reel_limit},
                "ai_images": pics,
                # older app builds read "portraits"
                "portraits": {"used": pics["used"], "limit": pics["limit"]},
                "plans": {"free": {"ai_images": AI_LIMITS["free"], "reels": FREE_REELS},
                          "pro": {"ai_images": AI_LIMITS["pro"]}, "studio": {"ai_images": AI_LIMITS["studio"]}},
                "free_max_seconds": FREE_MAX_SECONDS, "free_aspects": sorted(FREE_ASPECTS)}

    def check(self, uid: str, kind: str, *, pro_item: bool = False, seconds: float = 0, aspect: str = "9:16") -> bool:
        """Raise 402 when the free plan does not cover this reel or item. Returns whether the user pays."""
        if is_pro(uid):
            return True
        if pro_item:
            raise HTTPException(402, "This one is part of AtLast Pro")
        if kind in ("reels", "remix", "exports") and (seconds > FREE_MAX_SECONDS or aspect not in FREE_ASPECTS):
            raise HTTPException(402, "Longer reels and other sizes are part of AtLast Pro")
        if kind == "reels" and self.used(uid, "reels") >= FREE_REELS:
            raise HTTPException(402, f"You've used your {FREE_REELS} free reels this month")
        return False

    # ---------------------------------------------------------------- admin
    def stats(self) -> dict:
        month = self.month()
        users = [u for u in self.data if month in self.data[u]]
        return {"month": month, "active_users": len(users),
                "reels": sum(self.data[u][month].get("reels", 0) for u in users),
                "ai_pictures": sum(self.data[u][month].get("ai_images", 0) for u in users),
                "pack_pictures_used_ever": sum(v.get("packs_used", 0) for v in self.data.values()),
                "all_time_users": len(self.data)}
