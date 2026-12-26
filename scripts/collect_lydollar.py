#!/usr/bin/env python3
"""Scrape public Telegram channel @lydollar and archive rates + news to lydollar.json."""

from __future__ import annotations

import argparse
import html as html_lib
import json
import re
import sys
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

CHANNEL_URL = "https://t.me/s/lydollar"
HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "ar,en;q=0.9",
}
AR_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")
MAX_RATES = 50000
MAX_NEWS = 300


def strip_html(raw: str) -> str:
    s = re.sub(r"<br\s*/?>", "\n", raw, flags=re.I)
    s = re.sub(r"<[^>]+>", "", s)
    return html_lib.unescape(s).strip()


def classify_line(label: str, val_part: str, price: float, is_official: bool):
    compact = label.replace(" ", "")

    if is_official and ("سعر البيع" in label or compact == "البيع"):
        if 3.0 <= price <= 15.0:
            return ("cbl_sell", "الرسمي المركزي (بيع)", "CBL Official (Sell)", "official", "LYD")
    if is_official and ("سعر الشراء" in label or compact == "الشراء"):
        if 3.0 <= price <= 15.0:
            return ("cbl_buy", "الرسمي المركزي (شراء)", "CBL Official (Buy)", "official", "LYD")

    if "أونصة" in label or "اونصة" in label:
        if "ذهب" in label and 500 <= price <= 20000:
            return ("gold_oz_usd", "أونصة الذهب عالمياً", "Gold Ounce (Global)", "metals", "USD")
        if "فضة" in label and 5 <= price <= 500:
            return ("silver_oz_usd", "أونصة الفضة عالمياً", "Silver Ounce (Global)", "metals", "USD")
        return None

    if "فضة" in label:
        if 1 <= price <= 500:
            return ("silver_turkish", "فضة نادر تركية", "Turkish Silver", "metals", "LYD")
        return None

    if "ذهب" in label:
        if "كسر" in label:
            if "21" in compact and 100 <= price <= 6000:
                return ("gold_21_scrap", "كسر الذهب عيار 21", "Gold 21K Scrap", "metals", "LYD")
            if "24" in compact and 100 <= price <= 7000:
                return ("gold_24_scrap", "كسر الذهب عيار 24", "Gold 24K Scrap", "metals", "LYD")
            if 100 <= price <= 5000:
                return ("gold_18_scrap", "كسر الذهب عيار 18", "Gold 18K Scrap", "metals", "LYD")
        if "مستعمل" in label and 100 <= price <= 5000:
            return ("gold_18_used", "ذهب مستعمل عيار 18", "Gold 18K Used", "metals", "LYD")
        if "جديد" in label and 100 <= price <= 6000:
            return ("gold_18_new", "ذهب جديد عيار 18", "Gold 18K New", "metals", "LYD")
        return None

    if "تونسي" in label or "تونسي" in val_part:
        if 0.05 <= price <= 15.0:
            is_per_lyd = "تونسي" in val_part
            return (
                "tnd",
                "الدينار الليبي بالتونسي" if is_per_lyd else "الدينار التونسي",
                "LYD to TND" if is_per_lyd else "Tunisian Dinar",
                "currency",
                "TND" if is_per_lyd else "LYD",
            )
        return None

    if "مصري" in label or "مصري" in val_part or "جنيه" in label:
        if 0 < price <= 100:
            is_per_lyd = "مصري" in val_part or "جنيه" in val_part
            return (
                "egp",
                "الدينار الليبي بالمصري" if is_per_lyd else "الجنيه المصري",
                "LYD to EGP" if is_per_lyd else "Egyptian Pound",
                "currency",
                "EGP" if is_per_lyd else "LYD",
            )
        return None

    if "ليرة" in label or "ليرة" in val_part:
        if 0 < price <= 200:
            is_per_lyd = "ليرة" in val_part
            return (
                "try_lira",
                "الدينار الليبي بالليرة" if is_per_lyd else "الليرة التركية",
                "LYD to TRY" if is_per_lyd else "Turkish Lira",
                "currency",
                "TRY" if is_per_lyd else "LYD",
            )
        return None

    if "صك" in label:
        if 4.0 <= price <= 30.0:
            return ("usd_check", "الدولار صك", "USD Check", "currency", "LYD")
        return None

    if "حوالة" in label or ("تركيا" in label and "دولار" in label):
        if 4.0 <= price <= 30.0:
            return ("usd_turkey", "حوالة دولار تركيا", "USD Turkey Transfer", "currency", "LYD")
        return None

    if "يورو" in label:
        if 4.0 <= price <= 35.0:
            return ("eur", "اليورو", "Euro (EUR)", "currency", "LYD")
        return None

    if "باوند" in label or "استرليني" in label:
        if 5.0 <= price <= 40.0:
            return ("gbp", "الجنيه الإسترليني", "British Pound (GBP)", "currency", "LYD")
        return None

    if "دولار" in label:
        if 4.0 <= price <= 30.0 and "رسمي" not in label and "مصرف" not in label:
            return ("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", "LYD")
        return None

    if "دينار" in val_part and 0 < price <= 100000:
        clean_label = re.sub(r"[^\u0600-\u06FFa-zA-Z0-9\s]", "", label).strip()
        if 2 <= len(clean_label) <= 32:
            slug = re.sub(r"\s+", "_", clean_label)
            return (f"other_{slug}", clean_label, clean_label, "other", "LYD")
    return None


def parse_html(page_html: str):
    rates = []
    news = []
    oldest_id = None
    blocks = page_html.split('data-post="lydollar/')[1:]
    for b in blocks:
        mid_str = b.split('"', 1)[0]
        if not mid_str.isdigit():
            continue
        mid = int(mid_str)
        if oldest_id is None or mid < oldest_id:
            oldest_id = mid

        m_dt = re.search(r'datetime="([^"]+)"', b)
        raw_dt = m_dt.group(1) if m_dt else None
        try:
            dt_utc = datetime.fromisoformat(raw_dt.replace("Z", "+00:00")).astimezone(timezone.utc) if raw_dt else datetime.now(timezone.utc)
        except Exception:
            dt_utc = datetime.now(timezone.utc)
        ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")

        m_txt = re.search(r'<div class="tgme_widget_message_text[^"]*"[^>]*>(.*?)</div>', b, re.S)
        if not m_txt:
            continue
        text = strip_html(m_txt.group(1))
        if not text:
            continue

        is_official = (
            "المصرف المركزي" in text
            or "السعر الرسمي" in text
            or "المركزي" in text
            or ("سعر البيع:" in text and "سعر الشراء:" in text)
        )

        post_rates = []
        seen_keys = set()
        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line or "http" in line or "@lydollar" in line or line.startswith("⏰"):
                continue
            norm = line.translate(AR_DIGITS)
            if re.match(r"^[^\d]*\d{1,2}:\d{2}\s*$", norm):
                continue
            m_sep = re.search(r"[=:]", norm)
            if not m_sep:
                continue
            label = norm[: m_sep.start()].strip()
            val_part = norm[m_sep.end() :].strip()
            m_num = re.search(r"(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)", val_part)
            if not m_num:
                continue
            try:
                price = float(m_num.group(1).replace(",", ""))
            except ValueError:
                continue
            if price <= 0:
                continue
            meta = classify_line(label, val_part, price, is_official)
            if not meta or meta[0] in seen_keys:
                continue
            seen_keys.add(meta[0])
            post_rates.append(
                {
                    "msg_id": mid,
                    "asset_key": meta[0],
                    "label_ar": meta[1],
                    "label_en": meta[2],
                    "category": meta[3],
                    "unit": meta[4],
                    "price": round(price, 4),
                    "timestamp_utc": ts_utc,
                    "timestamp_libya": ts_ly,
                }
            )
        rates.extend(post_rates)

        if len(post_rates) == 0:
            m_url = re.search(r"https?://\S+", text)
            url = m_url.group(0) if m_url else None
            has_kw = any(k in text for k in ["الدولار", "الصكوك", "المركزي", "الذهب", "العملات", "الموازي", "مصرف", "اليورو", "الفضة"])
            if (url or has_kw) and not (("اللهم" in text or "اللَّهُم" in text) and not url):
                lines = [l.strip() for l in text.splitlines() if l.strip() and not l.strip().startswith("http") and "@lydollar" not in l]
                if lines:
                    title = re.sub(r"^[🚨💸💵🪙💎⚡🟢🔴🔥\s]+", "", lines[0]).strip()
                    if len(title) > 140:
                        title = title[:140] + "…"
                    body = "\n".join(l for l in lines[1:] if "التفاصيل" not in l and "تفاصيل" not in l).strip()
                    news.append(
                        {
                            "msg_id": mid,
                            "timestamp_utc": ts_utc,
                            "timestamp_libya": ts_ly,
                            "title": title,
                            "body": body,
                            "article_url": url,
                        }
                    )

    return rates, news, oldest_id


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, help="Output lydollar.json path")
    parser.add_argument("--pages", type=int, default=5)
    args = parser.parse_args()

    out_path = Path(args.out)
    existing_rates = {}
    existing_news = {}
    is_empty = True

    if out_path.exists():
        try:
            loaded = json.loads(out_path.read_text(encoding="utf-8"))
            for r in loaded.get("rates", []):
                existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
            for n in loaded.get("news", []):
                existing_news[int(n["msg_id"])] = n
            is_empty = len(existing_rates) == 0
        except Exception as exc:
            print(f"Warning: could not parse existing file: {exc}", file=sys.stderr)

    pages_to_fetch = 15 if is_empty and args.pages < 15 else args.pages
    next_before = None
    lowest = None
    for _ in range(pages_to_fetch):
        url = f"{CHANNEL_URL}?before={next_before}" if next_before else CHANNEL_URL
        req = urllib.request.Request(url, headers=HEADERS)
        try:
            body = urllib.request.urlopen(req, timeout=20).read().decode("utf-8", errors="replace")
        except Exception as exc:
            print(f"Fetch error ({url}): {exc}", file=sys.stderr)
            break
        rates, news, oldest = parse_html(body)
        for r in rates:
            existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
        for n in news:
            existing_news[int(n["msg_id"])] = n
        if oldest is None or (lowest is not None and oldest >= lowest):
            break
        lowest = oldest
        next_before = oldest

    ordered_rates = sorted(existing_rates.values(), key=lambda x: (x["timestamp_utc"], x["msg_id"], x["asset_key"]))[-MAX_RATES:]
    ordered_news = sorted(existing_news.values(), key=lambda x: (x["timestamp_utc"], x["msg_id"]), reverse=True)[:MAX_NEWS]

    payload = {
        "source": "@lydollar",
        "updated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "rates_count": len(ordered_rates),
        "news_count": len(ordered_news),
        "rates": ordered_rates,
        "news": ordered_news,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"Saved @lydollar archive: {len(ordered_rates)} rates, {len(ordered_news)} news items")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
