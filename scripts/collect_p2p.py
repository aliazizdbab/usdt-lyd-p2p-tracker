#!/usr/bin/env python3
"""Fetch live Binance P2P USDT/LYD prices on a 1-minute cadence.

Writes three artifacts into the target archive root directory (history-data branch):
  - months/YYYY-MM.json : compact columnar monthly archive for 1+ year storage
  - index.json          : manifest listing every available month and counts
  - history.json        : rolling last 48 hours of object snapshots for fast sync
"""

from __future__ import annotations

import argparse
import json
import sys
import time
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
COLS = ["t", "bb", "ba", "sb", "sa", "sp", "spp"]
ROLLING_HOURS = 48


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
                        item.get("privilegeDesc")
                        or item.get("privilegeType") is not None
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
        filtered = [
            o for o in working if median * 0.88 <= o["price"] <= median * 1.12
        ]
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
        "epoch": int(now_utc.timestamp()),
        "buy_best_price": round(buy_best, 4),
        "buy_avg_price": round(buy_avg, 4),
        "sell_best_price": round(sell_best, 4),
        "sell_avg_price": round(sell_avg, 4),
        "spread": round(spread, 4),
        "spread_percent": round(spread_pct, 2),
        "buy_sample_count": len(buy_top5),
        "sell_sample_count": len(sell_top5),
    }


def snap_to_row(snap: dict) -> list:
    if "epoch" in snap:
        t = int(snap["epoch"])
    else:
        ts = str(snap.get("timestamp_utc", "")).replace("Z", "+00:00")
        dt = datetime.fromisoformat(ts)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        t = int(dt.timestamp())
    return [
        t,
        round(float(snap["buy_best_price"]), 4),
        round(float(snap["buy_avg_price"]), 4),
        round(float(snap["sell_best_price"]), 4),
        round(float(snap["sell_avg_price"]), 4),
        round(float(snap["spread"]), 4),
        round(float(snap.get("spread_percent", 0.0)), 2),
    ]


def row_to_snap(row: list) -> dict:
    t = int(row[0])
    dt_utc = datetime.fromtimestamp(t, tz=timezone.utc)
    dt_ly = dt_utc + timedelta(hours=2)
    return {
        "timestamp_utc": dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "timestamp_libya": dt_ly.strftime("%Y-%m-%d %H:%M:%S"),
        "buy_best_price": row[1],
        "buy_avg_price": row[2],
        "sell_best_price": row[3],
        "sell_avg_price": row[4],
        "spread": row[5],
        "spread_percent": row[6] if len(row) > 6 else 0.0,
        "buy_sample_count": 5,
        "sell_sample_count": 5,
    }


def month_key_from_epoch(t: int) -> str:
    return datetime.fromtimestamp(t, tz=timezone.utc).strftime("%Y-%m")


def load_month_rows(path: Path) -> dict[int, list]:
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        rows = data.get("rows") if isinstance(data, dict) else []
        out: dict[int, list] = {}
        for r in rows or []:
            if isinstance(r, list) and len(r) >= 6:
                minute_key = int(r[0]) // 60
                out[minute_key] = r
        return out
    except Exception as exc:
        print(f"Warning: failed reading {path}: {exc}", file=sys.stderr)
        return {}


def write_archives(root: Path, new_snapshots: list[dict]) -> int:
    months_dir = root / "months"
    months_dir.mkdir(parents=True, exist_ok=True)
    history_path = root / "history.json"
    index_path = root / "index.json"

    # Load existing monthly buckets lazily, also migrating legacy history.json once.
    monthly_data: dict[str, dict[int, list]] = {}
    for mf in sorted(months_dir.glob("*.json")):
        monthly_data[mf.stem] = load_month_rows(mf)

    if history_path.exists():
        try:
            loaded = json.loads(history_path.read_text(encoding="utf-8"))
            legacy = (
                loaded.get("snapshots", [])
                if isinstance(loaded, dict)
                else loaded if isinstance(loaded, list) else []
            )
            for item in legacy:
                if not isinstance(item, dict):
                    continue
                try:
                    row = snap_to_row(item)
                except Exception:
                    continue
                mk = month_key_from_epoch(int(row[0]))
                bucket = monthly_data.setdefault(mk, {})
                minute_key = int(row[0]) // 60
                bucket.setdefault(minute_key, row)
        except Exception as exc:
            print(f"Warning: could not migrate history.json: {exc}", file=sys.stderr)

    # Merge new snapshots
    for snap in new_snapshots:
        row = snap_to_row(snap)
        mk = month_key_from_epoch(int(row[0]))
        bucket = monthly_data.setdefault(mk, {})
        bucket[int(row[0]) // 60] = row

    # Persist each month and build index.json
    index_months = []
    total_count = 0
    latest_epoch = 0

    for mk in sorted(monthly_data.keys()):
        bucket = monthly_data[mk]
        if not bucket:
            continue
        ordered_rows = [bucket[k] for k in sorted(bucket.keys())]
        m_last_epoch = int(ordered_rows[-1][0])
        if m_last_epoch > latest_epoch:
            latest_epoch = m_last_epoch
        m_updated_utc = datetime.fromtimestamp(
            m_last_epoch, tz=timezone.utc
        ).strftime("%Y-%m-%dT%H:%M:%SZ")

        m_payload = {
            "month": mk,
            "cols": COLS,
            "updated_utc": m_updated_utc,
            "count": len(ordered_rows),
            "rows": ordered_rows,
        }
        (months_dir / f"{mk}.json").write_text(
            json.dumps(m_payload, separators=(",", ":"), ensure_ascii=False),
            encoding="utf-8",
        )
        index_months.append(
            {
                "month": mk,
                "path": f"months/{mk}.json",
                "count": len(ordered_rows),
                "updated_utc": m_updated_utc,
            }
        )
        total_count += len(ordered_rows)

    updated_utc = (
        datetime.fromtimestamp(latest_epoch, tz=timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        )
        if latest_epoch > 0
        else datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    )

    index_payload = {
        "pair": "USDT/LYD",
        "source": "Binance P2P",
        "interval_seconds": 60,
        "updated_utc": updated_utc,
        "total_count": total_count,
        "months": index_months,
    }
    index_path.write_text(
        json.dumps(index_payload, separators=(",", ":"), ensure_ascii=False),
        encoding="utf-8",
    )

    # Rolling 48-hour object feed for fast incremental app sync & compatibility
    cutoff_epoch = int(
        (datetime.now(timezone.utc) - timedelta(hours=ROLLING_HOURS)).timestamp()
    )
    rolling_rows: list[list] = []
    for mk in sorted(monthly_data.keys())[-2:]:
        for k in sorted(monthly_data[mk].keys()):
            r = monthly_data[mk][k]
            if int(r[0]) >= cutoff_epoch:
                rolling_rows.append(r)

    rolling_snaps = [row_to_snap(r) for r in rolling_rows]
    history_payload = {
        "pair": "USDT/LYD",
        "source": "Binance P2P",
        "interval_seconds": 60,
        "updated_utc": updated_utc,
        "count": len(rolling_snaps),
        "snapshots": rolling_snaps,
    }
    history_path.write_text(
        json.dumps(history_payload, separators=(",", ":"), ensure_ascii=False),
        encoding="utf-8",
    )

    return total_count


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Binance P2P USDT/LYD 1-min collector")
    parser.add_argument(
        "legacy_out",
        nargs="?",
        help="Optional legacy single-file output path (history.json)",
    )
    parser.add_argument(
        "--root",
        help="Archive root directory containing index.json, history.json, months/",
    )
    parser.add_argument(
        "--loop-minutes",
        type=int,
        default=1,
        help="How many minutes this invocation should loop (default: 1)",
    )
    parser.add_argument(
        "--interval-seconds",
        type=int,
        default=60,
        help="Seconds between fetches in loop mode (default: 60)",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.root:
        root = Path(args.root)
    elif args.legacy_out:
        root = Path(args.legacy_out).parent
    else:
        root = Path(".")

    root.mkdir(parents=True, exist_ok=True)
    interval = max(1, args.interval_seconds)
    total_iterations = max(1, (max(1, args.loop_minutes) * 60) // interval)
    if args.loop_minutes == 1 and interval == 60:
        total_iterations = 1

    collected: list[dict] = []
    start_monotonic = time.monotonic()

    for i in range(total_iterations):
        target_time = start_monotonic + (i * interval)
        now_mono = time.monotonic()
        if i > 0 and target_time > now_mono:
            time.sleep(target_time - now_mono)

        try:
            snap = collect_snapshot()
            collected.append(snap)
            print(
                f"[{i + 1}/{total_iterations}] {snap['timestamp_libya']} LYD: "
                f"BUY={snap['buy_best_price']} (avg5={snap['buy_avg_price']}), "
                f"SELL={snap['sell_best_price']} (avg5={snap['sell_avg_price']})"
            )
            # Persist incrementally after every fetch so progress is never lost
            total = write_archives(root, collected)
            print(f"    -> Saved archive (total_count={total})")
        except Exception as exc:
            print(f"[{i + 1}/{total_iterations}] Fetch failed: {exc}", file=sys.stderr)

    if not collected:
        print("Error: no snapshots collected in this run.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
