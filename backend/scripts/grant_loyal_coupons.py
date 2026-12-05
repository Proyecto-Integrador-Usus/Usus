"""Script para otorgar cupones de $50 MXN a usuarios con >10 min navegando."""

from __future__ import annotations

import argparse
from datetime import UTC, datetime

from app.core.config import get_settings
from app.db.mongo import MongoDatabase
from app.services.coupons_service import (
    COUPON_CODE,
    DISCOUNT_MXN,
    REQUIRED_BROWSING_SECONDS,
)


def grant_pending_coupons(min_seconds: int = REQUIRED_BROWSING_SECONDS) -> int:
    settings = get_settings()
    mongo = MongoDatabase(settings.mongo_uri, settings.mongo_db)
    col = mongo.get_database()["user_coupons"]
    now = datetime.now(UTC).isoformat()
    result = col.update_many(
        {"browsing_seconds": {"$gte": min_seconds}, "unlocked": {"$ne": True}},
        {
            "$set": {
                "unlocked": True,
                "used": False,
                "coupon_code": COUPON_CODE,
                "discount_mxn": DISCOUNT_MXN,
                "unlocked_at": now,
            }
        },
    )
    return int(result.modified_count)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Otorga cupón USUS50 ($50 MXN) tras >10 minutos navegando."
    )
    parser.add_argument(
        "--min-seconds",
        type=int,
        default=REQUIRED_BROWSING_SECONDS,
        help="Segundos mínimos de navegación (default: 600 = 10 min).",
    )
    args = parser.parse_args()
    granted = grant_pending_coupons(min_seconds=args.min_seconds)
    print(f"Cupones USUS50 ($50 MXN) otorgados: {granted}")


if __name__ == "__main__":
    main()
