#!/usr/bin/env python3
"""Collect Binance P2P USDT/LYD Order Book Depth & Order Flow events into p2p_depth.json."""

from __future__ import annotations

import argparse
import json
import sys
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

ENDPOINT = "https://p2p.binance.com/bapi/c2c/v2/friendly/c2c/adv/search"
HEADERS = {
    "Content-Type": "application/json",
    "Accept": "application/json",
    "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
    "Origin": "https://p2p.binance.com",
    "Referer": "https://p2p.binance.com/en/trade/all-payments/USDT?fiat=LYD",
}
MAX_SNAPSHOTS = 360


def fetch_side(trade_type: str, pages: int = 2, rows: int = 20):
    by_id = {}
    for page in range(1, pages + 1):
        body = json.dumps({
            "asset": "USDT",
            "fiat": "LYD",
            "merchantCheck": False,
            "page": page,
            "payTypes": [],
            "publisherType": None,
            "rows": rows,
            "tradeType": trade_type,
        }).encode("utf-8")
        try:
            req = urllib.request.Request(ENDPOINT, data=body, headers=HEADERS)
            raw = urllib.request.urlopen(req, timeout=15).read().decode("utf-8", errors="replace")
            data = json.loads(raw).get("data") or []
        except Exception as exc:
            print(f"Fetch error ({trade_type} p={page}): {exc}", file=sys.stderr)
            break
        if not data:
            break
        for item in data:
            adv = item.get("adv") or {}
            advertiser = item.get("advertiser") or {}
            adv_no = str(adv.get("advNo") or "")
            try:
                price = float(adv.get("price") or 0)
            except (TypeError, ValueError):
                continue
            if not adv_no or price <= 0:
                continue
            try:
                qty = float(adv.get("tradableQuantity") or 0)
                min_a = float(adv.get("minSingleTransAmount") or 0)
                max_a = float(adv.get("maxSingleTransAmount") or 0)
            except (TypeError, ValueError):
                qty, min_a, max_a = 0.0, 0.0, 0.0
            methods = []
            for m in adv.get("tradeMethods") or []:
                nm = str(m.get("tradeMethodShortName") or m.get("tradeMethodName") or m.get("identifier") or "").strip()
                if nm and nm not in methods:
                    methods.append(nm)
            by_id[adv_no] = {
                "id": adv_no,
                "side": trade_type,
                "p": round(price, 4),
                "q": round(qty, 2),
                "min": round(min_a, 2),
                "max": round(max_a, 2),
                "nick": str(advertiser.get("nickName") or ""),
                "moc": int(advertiser.get("monthOrderCount") or 0),
                "mfr": round(float(advertiser.get("monthFinishRate") or 0), 4),
                "pr": round(float(advertiser.get("positiveRate") or 0), 4),
                "pm": methods[:4],
                "m": 1 if advertiser.get("userType") == "merchant" else 0,
            }
        if len(data) < rows:
            break
    ads = list(by_id.values())
    ads.sort(key=lambda x: x["p"], reverse=(trade_type == "SELL"))
    return ads


def diff_snapshots(prev, curr, ts_utc: str):
    if not prev:
        return [], 0.0, 0.0
    events = []
    filled_sum = 0.0
    cancelled_sum = 0.0

    new_moc = {}
    for a in curr["buy"] + curr["sell"]:
        nick = a.get("nick", "")
        new_moc[nick] = max(new_moc.get(nick, 0), int(a.get("moc", 0)))

    for side_key, side_name in (("buy", "BUY"), ("sell", "SELL")):
        old_map = {a["id"]: a for a in prev.get(side_key, [])}
        new_map = {a["id"]: a for a in curr.get(side_key, [])}

        for aid, cur_a in new_map.items():
            old_a = old_map.get(aid)
            if old_a is None:
                events.append({
                    "ts": ts_utc, "id": aid, "side": side_name, "type": "added",
                    "p": cur_a["p"], "dq": cur_a["q"], "rq": cur_a["q"], "nick": cur_a["nick"],
                })
                continue
            drop = old_a["q"] - cur_a["q"]
            if drop >= 1.0:
                filled_sum += drop
                events.append({
                    "ts": ts_utc, "id": aid, "side": side_name, "type": "filled",
                    "p": cur_a["p"], "dq": round(drop, 2), "rq": cur_a["q"], "nick": cur_a["nick"],
                })
            if abs(cur_a["p"] - old_a["p"]) >= 0.005:
                events.append({
                    "ts": ts_utc, "id": aid, "side": side_name, "type": "repriced",
                    "p": cur_a["p"], "op": old_a["p"], "dq": cur_a["q"], "rq": cur_a["q"], "nick": cur_a["nick"],
                })

        for aid, old_a in old_map.items():
            if aid in new_map:
                continue
            lm = new_moc.get(old_a.get("nick", ""), 0)
            likely_filled = (
                lm > int(old_a.get("moc", 0))
                or (old_a["min"] > 0 and old_a["q"] * old_a["p"] <= old_a["min"] * 1.5)
                or old_a["q"] <= 60.0
            )
            etype = "filled" if likely_filled else "cancelled"
            if likely_filled:
                filled_sum += old_a["q"]
            else:
                cancelled_sum += old_a["q"]
            events.append({
                "ts": ts_utc, "id": aid, "side": side_name, "type": etype,
                "p": old_a["p"], "dq": round(old_a["q"], 2), "rq": 0.0, "nick": old_a["nick"],
            })

    return events[:80], round(filled_sum, 2), round(cancelled_sum, 2)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    out_path = Path(args.out)
    existing = []
    if out_path.exists():
        try:
            loaded = json.loads(out_path.read_text(encoding="utf-8"))
            existing = loaded.get("snapshots") or []
        except Exception:
            existing = []

    buy_ads = fetch_side("BUY")
    sell_ads = fetch_side("SELL")
    if not buy_ads and not sell_ads:
        print("No P2P depth ads returned", file=sys.stderr)
        return 0

    dt_utc = datetime.now(timezone.utc)
    ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
    ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")
    curr = {"ts": ts_utc, "ts_ly": ts_ly, "buy": buy_ads, "sell": sell_ads}
    prev = existing[-1] if existing else None
    events, filled_u, cancelled_u = diff_snapshots(prev, curr, ts_utc)
    curr["events"] = events
    curr["filled"] = filled_u
    curr["cancelled"] = cancelled_u

    existing.append(curr)
    existing = existing[-MAX_SNAPSHOTS:]
    payload = {
        "updated_utc": ts_utc,
        "count": len(existing),
        "snapshots": existing,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"Saved p2p_depth.json: {len(existing)} snapshots (buy={len(buy_ads)}, sell={len(sell_ads)}, filled={filled_u}, cancelled={cancelled_u})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
