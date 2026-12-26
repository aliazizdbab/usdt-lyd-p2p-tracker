#!/usr/bin/env python3
"""Fetch live Binance P2P USDT/LYD prices and append to history.json."""

from __future__ import annotations

import json
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

ENDPOINT = "https://p2p.binance.com/bapi/c2c/v2/friendly/c2c/adv/search"
HEADERS = {
    "Content-Type": "application/json",
    "Accept": "application/json",
    "User-Agent": (
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    ),
    "Origin": "https://p2p.binance.com",
    "Referer": "https://p2p.binance.com/en/trade/all-payments/USDT?fiat=LYD",
}
MAX_RECORDS = 15000  # ~100+ days at 10-minute intervals


def fetch_offers(trade_type: str, max_retries: int = 3) -> list[dict]:
    payload = json.dumps(
        {
            "asset": "USDT",
            "fiat": "LYD",
            "merchantCheck": False,
            "page": 1,
            "payTypes": [],
            "publisherType": None,
            "rows": 10,
            "tradeType": trade_type,
        }
    ).encode("utf-8")

    last_err: Exception | None = None
    for attempt in range(max_retries):
        try:
            req = urllib.request.Request(
                ENDPOINT, data=payload, headers=HEADERS, method="POST"
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read().decode("utf-8")
                data = json.loads(raw).get("data") or []
                offers = []
                for item in data:
                    adv = item.get("adv") or {}
                    try:
                        price = float(adv.get("price", 0))
                    except (TypeError, ValueError):
                        continue
                    if price <= 0:
                        continue
                    tradable = float(adv.get("tradableQuantity") or 0)
                    is_promoted = bool(
                        item.get("privilegeDesc") or item.get("privilegeType") is not None
                    )
                    offers.append(
                        {
                            "price": price,
                            "tradable": tradable,
                            "is_promoted": is_promoted,
                        }
                    )
                if offers:
                    return offers
                last_err = RuntimeError(f"Empty {trade_type} list")
        except Exception as exc:
            last_err = exc
        time.sleep(1.0 * (2**attempt))

    raise RuntimeError(f"Failed to fetch {trade_type}: {last_err}")


def filter_valid(offers: list[dict]) -> list[dict]:
    if not offers:
        return offers
    non_promoted = [o for o in offers if not o["is_promoted"]]
    working = non_promoted if len(non_promoted) >= 5 else list(offers)

    tradable = [o for o in working if o["tradable"] > 0]
    if len(tradable) >= 3:
        working = tradable

    if len(working) >= 5:
        prices = sorted(o["price"] for o in working)
        median = prices[len(prices) // 2]
        filtered = [o for o in working if median * 0.88 <= o["price"] <= median * 1.12]
        if len(filtered) >= 3:
            working = filtered

    return working


def collect_snapshot() -> dict:
    buy_offers = filter_valid(fetch_offers("BUY"))
    sell_offers = filter_valid(fetch_offers("SELL"))

    buy_offers.sort(key=lambda o: o["price"])
    sell_offers.sort(key=lambda o: o["price"], reverse=True)

    buy_top5 = [o["price"] for o in buy_offers[:5]]
    sell_top5 = [o["price"] for o in sell_offers[:5]]

    buy_best = buy_top5[0]
    buy_avg = sum(buy_top5) / len(buy_top5)
    sell_best = sell_top5[0]
    sell_avg = sum(sell_top5) / len(sell_top5)

    spread = buy_best - sell_best
    base = sell_best if sell_best > 0 else buy_best
    spread_pct = (spread / base) * 100.0 if base > 0 else 0.0

    now_utc = datetime.now(timezone.utc).replace(microsecond=0)
    now_ly = now_utc + timedelta(hours=2)

    return {
        "timestamp_utc": now_utc.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "timestamp_libya": now_ly.strftime("%Y-%m-%d %H:%M:%S"),
        "buy_best_price": round(buy_best, 4),
        "buy_avg_price": round(buy_avg, 4),
        "sell_best_price": round(sell_best, 4),
        "sell_avg_price": round(sell_avg, 4),
        "spread": round(spread, 4),
        "spread_percent": round(spread_pct, 2),
        "buy_sample_count": len(buy_top5),
        "sell_sample_count": len(sell_top5),
    }


def main() -> int:
    out_path = Path(sys.argv[1] if len(sys.argv) > 1 else "history.json")
    existing: list[dict] = []
    if out_path.exists():
        try:
            loaded = json.loads(out_path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict) and isinstance(loaded.get("snapshots"), list):
                existing = loaded["snapshots"]
            elif isinstance(loaded, list):
                existing = loaded
        except Exception as exc:
            print(f"Warning: could not parse existing history: {exc}", file=sys.stderr)

    snap = collect_snapshot()
    existing.append(snap)

    # Deduplicate by UTC minute (YYYY-MM-DDTHH:MM) keeping latest
    dedup: dict[str, dict] = {}
    for row in existing:
        ts = str(row.get("timestamp_utc", ""))
        key = ts[:16] if len(ts) >= 16 else ts
        if key:
            dedup[key] = row

    ordered = [dedup[k] for k in sorted(dedup.keys())][-MAX_RECORDS:]

    payload = {
        "pair": "USDT/LYD",
        "source": "Binance P2P",
        "updated_utc": snap["timestamp_utc"],
        "count": len(ordered),
        "snapshots": ordered,
    }

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(
        json.dumps(payload, separators=(",", ":"), ensure_ascii=False),
        encoding="utf-8",
    )
    print(
        f"Recorded snapshot at {snap['timestamp_libya']} LYD: "
        f"BUY={snap['buy_best_price']} (avg5={snap['buy_avg_price']}), "
        f"SELL={snap['sell_best_price']} (avg5={snap['sell_avg_price']}), "
        f"total={len(ordered)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
