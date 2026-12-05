from datetime import UTC, datetime

from app.db.mongo import MongoDatabase

REQUIRED_BROWSING_SECONDS = 600
COUPON_CODE = "USUS50"
DISCOUNT_MXN = 50.0


class CouponsService:
    """Gestiona tiempo de navegación y cupón de $50 MXN en MongoDB."""

    def __init__(self, mongo_db: MongoDatabase) -> None:
        self._mongo_db = mongo_db

    def _col(self):
        return self._mongo_db.get_database()["user_coupons"]

    def get_status(self, user_id: int) -> dict:
        doc = self._col().find_one({"user_id": user_id}, {"_id": 0})
        if doc is None:
            return {
                "user_id": user_id,
                "browsing_seconds": 0,
                "required_seconds": REQUIRED_BROWSING_SECONDS,
                "remaining_seconds": REQUIRED_BROWSING_SECONDS,
                "unlocked": False,
                "used": False,
                "coupon_code": None,
                "discount_mxn": 0.0,
            }
        secs = int(doc.get("browsing_seconds", 0))
        unlocked = bool(doc.get("unlocked", secs >= REQUIRED_BROWSING_SECONDS))
        used = bool(doc.get("used", False))
        return {
            "user_id": user_id,
            "browsing_seconds": secs,
            "required_seconds": REQUIRED_BROWSING_SECONDS,
            "remaining_seconds": max(0, REQUIRED_BROWSING_SECONDS - secs),
            "unlocked": unlocked,
            "used": used,
            "coupon_code": COUPON_CODE if unlocked else None,
            "discount_mxn": DISCOUNT_MXN if (unlocked and not used) else 0.0,
        }

    def record_browsing(self, user_id: int, seconds: int) -> dict:
        delta = max(0, min(int(seconds), 300))
        col = self._col()
        existing = col.find_one({"user_id": user_id}) or {}
        new_total = int(existing.get("browsing_seconds", 0)) + delta
        already_unlocked = bool(existing.get("unlocked", False))
        unlocked = already_unlocked or new_total >= REQUIRED_BROWSING_SECONDS
        update_doc = {
            "user_id": user_id,
            "browsing_seconds": new_total,
            "unlocked": unlocked,
            "used": bool(existing.get("used", False)),
            "coupon_code": COUPON_CODE if unlocked else None,
            "discount_mxn": DISCOUNT_MXN if unlocked else 0.0,
            "updated_at": datetime.now(UTC).isoformat(),
        }
        if unlocked and not existing.get("unlocked_at"):
            update_doc["unlocked_at"] = datetime.now(UTC).isoformat()

        col.update_one({"user_id": user_id}, {"$set": update_doc}, upsert=True)
        return self.get_status(user_id)

    def redeem(self, user_id: int) -> dict:
        col = self._col()
        status = self.get_status(user_id)
        if not status["unlocked"] or status["used"]:
            return {"applied": False, "discount_mxn": 0.0, **status}
        col.update_one(
            {"user_id": user_id},
            {
                "$set": {
                    "used": True,
                    "used_at": datetime.now(UTC).isoformat(),
                }
            },
        )
        updated = self.get_status(user_id)
        return {"applied": True, "discount_mxn": DISCOUNT_MXN, **updated}
