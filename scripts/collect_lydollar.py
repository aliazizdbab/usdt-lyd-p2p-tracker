#!/usr/bin/env python3
"""Scrape public Telegram channel @lydollar and archive rates + news to lydollar.json."""

from __future__ import annotations

import argparse
import html as html_lib
import json
import os
import re
import sys
import time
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
MAX_RATES = 250000
MAX_NEWS = 400


def strip_html(raw: str) -> str:
    s = re.sub(r"<br\s*/?>", "\n", raw, flags=re.I)
    s = re.sub(r"<[^>]+>", "", s)
    return html_lib.unescape(s).strip()


def classify_line(label: str, val_part: str, price: float, is_official: bool):
    compact = label.replace(" ", "")

    if is_official and ("سعر البيع" in label or compact == "البيع"):
        if 1.0 <= price <= 15.0:
            return ("cbl_sell", "الرسمي المركزي (بيع)", "CBL Official (Sell)", "official", "LYD")
    if is_official and ("سعر الشراء" in label or compact == "الشراء"):
        if 1.0 <= price <= 15.0:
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
        if 3.0 <= price <= 30.0:
            return ("usd_check", "الدولار صك", "USD Check", "currency", "LYD")
        return None

    if "حوالة" in label or ("تركيا" in label and "دولار" in label):
        if 3.0 <= price <= 30.0:
            return ("usd_turkey", "حوالة دولار تركيا", "USD Turkey Transfer", "currency", "LYD")
        return None

    if "يورو" in label:
        if 3.0 <= price <= 35.0:
            return ("eur", "اليورو", "Euro (EUR)", "currency", "LYD")
        return None

    if "باوند" in label or "استرليني" in label:
        if 4.0 <= price <= 40.0:
            return ("gbp", "الجنيه الإسترليني", "British Pound (GBP)", "currency", "LYD")
        return None

    if "دولار" in label:
        if 3.0 <= price <= 30.0 and "رسمي" not in label and "مصرف" not in label:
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
                    "source": "lydollar",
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


def normalize_digits(s: str) -> str:
    return s.translate(AR_DIGITS)


def fetch_almashhad_recent():
    rates = []
    news = []
    cat_url = "https://almashhadlibya.com/category/economic-news/currency-prices/"
    try:
        req = urllib.request.Request(cat_url, headers=HEADERS)
        body = urllib.request.urlopen(req, timeout=12).read().decode("utf-8", errors="replace")
        ids = []
        for m in re.finditer(r"https://almashhadlibya\.com/economic-news/currency-prices/(\d+)", body):
            aid = int(m.group(1))
            if aid not in ids:
                ids.append(aid)
            if len(ids) >= 2:
                break
        for aid in ids:
            try:
                art_url = f"https://almashhadlibya.com/economic-news/currency-prices/{aid}"
                art = urllib.request.urlopen(urllib.request.Request(art_url, headers=HEADERS), timeout=12).read().decode("utf-8", errors="replace")
                msg_id = 900000000 + aid
                m_dt = re.search(r'article:published_time"\s+content="([^"]+)"|datePublished"\s*:\s*"([^"]+)"', art)
                raw_dt = (m_dt.group(1) or m_dt.group(2)) if m_dt else None
                try:
                    dt_utc = datetime.fromisoformat(raw_dt.replace("Z", "+00:00")).astimezone(timezone.utc) if raw_dt else datetime.now(timezone.utc)
                except Exception:
                    dt_utc = datetime.now(timezone.utc)
                ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
                ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")
                m_h1 = re.search(r"<h1[^>]*>(.*?)</h1>", art, re.S)
                title = strip_html(m_h1.group(1)) if m_h1 else ""
                paras = [normalize_digits(strip_html(p)) for p in re.findall(r"<p[^>]*>(.*?)</p>", art, re.S)]
                paras = [p for p in paras if p]
                full = "\n".join(paras)
                seen = set()

                def add_r(key, ar, en, cat, unit, val, lo, hi):
                    if key in seen or not (lo <= val <= hi):
                        return
                    seen.add(key)
                    rates.append({
                        "msg_id": msg_id,
                        "asset_key": key,
                        "label_ar": ar,
                        "label_en": en,
                        "category": cat,
                        "unit": unit,
                        "price": round(val, 4),
                        "timestamp_utc": ts_utc,
                        "timestamp_libya": ts_ly,
                        "source": "almashhad",
                    })

                def ext(pat):
                    m = re.search(pat, full)
                    return float(m.group(1).replace(",", "")) if m else None

                cash_g = ext(r"(\d+(?:\.\d+)?)\s*دينار\w*\s*(?:للدولار\s*)?نقد")
                if cash_g is not None:
                    add_r("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", "LYD", cash_g, 4.0, 30.0)
                chk_g = ext(r"(\d+(?:\.\d+)?)\s*دينار\w*\s*(?:عبر\s*(?:التعاملات\s*)?)?بالصكوك")
                if chk_g is not None:
                    add_r("usd_check", "الدولار صك", "USD Check", "currency", "LYD", chk_g, 4.0, 30.0)

                tri = ext(r"طرابلس[^.\d]{0,30}(\d{1,2}\.\d{1,3})")
                if tri is not None:
                    add_r("usd_cash_tripoli", "الدولار كاش — طرابلس", "USD Cash — Tripoli", "currency", "LYD", tri, 4.0, 30.0)
                ben = ext(r"بنغازي[^.\d]{0,30}(\d{1,2}\.\d{1,3})")
                if ben is not None:
                    add_r("usd_cash_benghazi", "الدولار كاش — بنغازي", "USD Cash — Benghazi", "currency", "LYD", ben, 4.0, 30.0)
                zli = ext(r"زليتن[^.\d]{0,30}(\d{1,2}\.\d{1,3})")
                if zli is not None:
                    add_r("usd_cash_zliten", "الدولار كاش — زليتن", "USD Cash — Zliten", "currency", "LYD", zli, 4.0, 30.0)

                bcd = ext(r"التجارة\s+والتنمية\s*[:\-]?\s*(\d{1,2}\.\d{1,3})")
                if bcd is not None:
                    add_r("usd_check_bcd", "صك التجارة والتنمية", "Check — BCD Bank", "currency", "LYD", bcd, 4.0, 30.0)
                jum = ext(r"الجمهورية\s*[:\-]?\s*(\d{1,2}\.\d{1,3})")
                if jum is not None:
                    add_r("usd_check_jumhouria", "صك مصرف الجمهورية", "Check — Jumhouria Bank", "currency", "LYD", jum, 4.0, 30.0)
                wah = ext(r"الوحدة\s*[:\-]?\s*(\d{1,2}\.\d{1,3})")
                if wah is not None:
                    add_r("usd_check_wahda", "صك مصرف الوحدة", "Check — Wahda Bank", "currency", "LYD", wah, 4.0, 30.0)

                if "usd_cash" not in seen and tri is not None:
                    add_r("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", "LYD", tri, 4.0, 30.0)
                if "usd_check" not in seen:
                    bvals = [v for v in (bcd, jum, wah) if v is not None]
                    if bvals:
                        add_r("usd_check", "الدولار صك", "USD Check", "currency", "LYD", sum(bvals) / len(bvals), 4.0, 30.0)

                if title:
                    summary = next((p for p in paras if len(p) > 40 and "امساكية" not in p and "adsbygoogle" not in p), "")
                    news.append({
                        "msg_id": msg_id,
                        "timestamp_utc": ts_utc,
                        "timestamp_libya": ts_ly,
                        "title": (title[:140] + "…") if len(title) > 140 else title,
                        "body": (summary[:320] + "…") if len(summary) > 320 else summary,
                        "article_url": art_url,
                    })
            except Exception as exc:
                print(f"Almashhad article error ({aid}): {exc}", file=sys.stderr)
    except Exception as exc:
        print(f"Almashhad index error: {exc}", file=sys.stderr)
    return rates, news


DOLLAR2DAY_API_URL = "https://www.dollar2day.com/api/live-data"

# Canonical mapping from Dollar2Day JSON keys to app asset metadata
DOLLAR2DAY_ASSET_MAP = {
    "USD": ("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", 3.0, 30.0),
    "EUR": ("eur", "اليورو", "Euro (EUR)", "currency", 3.0, 35.0),
    "GBP": ("gbp", "الجنيه الإسترليني", "British Pound (GBP)", "currency", 4.0, 40.0),
    "TRY": ("try_lira", "الليرة التركية", "Turkish Lira", "currency", 0.01, 10.0),
    "TND": ("tnd", "الدينار التونسي", "Tunisian Dinar", "currency", 0.5, 15.0),
    "EGP": ("egp", "الجنيه المصري", "Egyptian Pound", "currency", 0.01, 10.0),
    "SAR": ("sar", "الريال السعودي", "Saudi Riyal (SAR)", "currency", 0.5, 15.0),
    "GOLD_18K": ("gold_18_scrap", "كسر الذهب عيار 18", "Gold 18K Scrap", "metals", 50.0, 5000.0),
    "GOLD_21K": ("gold_21_scrap", "كسر الذهب عيار 21", "Gold 21K Scrap", "metals", 60.0, 6000.0),
}

DOLLAR2DAY_HISTORY_MAP = {
    "usd": ("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", 3.0, 30.0),
    "eur": ("eur", "اليورو", "Euro (EUR)", "currency", 3.0, 35.0),
    "gbp": ("gbp", "الجنيه الإسترليني", "British Pound (GBP)", "currency", 4.0, 40.0),
    "try": ("try_lira", "الليرة التركية", "Turkish Lira", "currency", 0.01, 10.0),
    "tnd": ("tnd", "الدينار التونسي", "Tunisian Dinar", "currency", 0.5, 15.0),
    "egp": ("egp", "الجنيه المصري", "Egyptian Pound", "currency", 0.01, 10.0),
    "sar": ("sar", "الريال السعودي", "Saudi Riyal (SAR)", "currency", 0.5, 15.0),
    "gold": ("gold_18_scrap", "كسر الذهب عيار 18", "Gold 18K Scrap", "metals", 50.0, 5000.0),
}


def _dollar2day_api_headers():
    widget_key = os.environ.get("DOLLAR2DAY_WIDGET_KEY", "").strip()
    bearer = os.environ.get("DOLLAR2DAY_API_TOKEN", "").strip()
    origin = os.environ.get("DOLLAR2DAY_ORIGIN", "https://aliazizdbab.github.io").strip()
    if not widget_key and not bearer:
        return None
    hdrs = {
        "User-Agent": HEADERS["User-Agent"],
        "Accept": "application/json",
    }
    if widget_key:
        hdrs["X-Widget-Key"] = widget_key
        if origin:
            hdrs["Origin"] = origin
            hdrs["Referer"] = origin.rstrip("/") + "/"
    elif bearer:
        hdrs["Authorization"] = f"Bearer {bearer}"
    return hdrs


def parse_dollar2day_rates_live(payload: dict):
    rates = []
    if not isinstance(payload, dict):
        return rates
    libya = (payload.get("countries") or {}).get("libya") or {}
    raw_dt = payload.get("updated_at")
    try:
        dt_utc = datetime.fromisoformat(str(raw_dt).replace("Z", "+00:00")).astimezone(timezone.utc) if raw_dt else datetime.now(timezone.utc)
    except Exception:
        dt_utc = datetime.now(timezone.utc)
    ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
    ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")
    msg_id = 800000000 + int(dt_utc.timestamp() // 60)

    parallel = libya.get("parallel") or {}
    for code, (asset_key, ar, en, cat, lo, hi) in DOLLAR2DAY_ASSET_MAP.items():
        entry = parallel.get(code)
        if not isinstance(entry, dict):
            continue
        val = entry.get("price")
        if val is None:
            continue
        try:
            fval = float(val)
        except (TypeError, ValueError):
            continue
        if lo <= fval <= hi:
            rates.append({
                "msg_id": msg_id,
                "asset_key": asset_key,
                "label_ar": ar,
                "label_en": en,
                "category": cat,
                "unit": "LYD",
                "price": round(fval, 4),
                "timestamp_utc": ts_utc,
                "timestamp_libya": ts_ly,
                "source": "dollar2day",
            })

    official = libya.get("official") or {}
    usd_off = official.get("USD")
    if isinstance(usd_off, dict) and usd_off.get("price") is not None:
        try:
            oval = float(usd_off["price"])
            if 1.0 <= oval <= 15.0:
                rates.append({
                    "msg_id": msg_id,
                    "asset_key": "cbl_sell",
                    "label_ar": "الرسمي المركزي (بيع)",
                    "label_en": "CBL Official (Sell)",
                    "category": "official",
                    "unit": "LYD",
                    "price": round(oval, 4),
                    "timestamp_utc": ts_utc,
                    "timestamp_libya": ts_ly,
                    "source": "dollar2day",
                })
        except (TypeError, ValueError):
            pass

    return rates


def parse_dollar2day_history(code: str, payload: dict):
    rates = []
    if not isinstance(payload, dict):
        return rates
    meta = DOLLAR2DAY_HISTORY_MAP.get(code.lower())
    if not meta:
        return rates
    asset_key, ar, en, cat, lo, hi = meta
    dates = payload.get("dates") or []
    parallel = payload.get("parallel") or []
    official = payload.get("official") or []

    for idx, d_str in enumerate(dates):
        try:
            # Pin daily historical candle to 12:00 UTC (14:00 Libya)
            dt_utc = datetime.strptime(str(d_str)[:10], "%Y-%m-%d").replace(hour=12, tzinfo=timezone.utc)
        except Exception:
            continue
        ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")
        # Deterministic unique daily msg_id in 810M range (no collision with 800M minute live IDs)
        msg_id = 810000000 + int(dt_utc.timestamp() // 86400)

        if idx < len(parallel) and parallel[idx] is not None:
            try:
                pval = float(parallel[idx])
                if lo <= pval <= hi:
                    rates.append({
                        "msg_id": msg_id,
                        "asset_key": asset_key,
                        "label_ar": ar,
                        "label_en": en,
                        "category": cat,
                        "unit": "LYD",
                        "price": round(pval, 4),
                        "timestamp_utc": ts_utc,
                        "timestamp_libya": ts_ly,
                        "source": "dollar2day",
                    })
            except (TypeError, ValueError):
                pass

        if code.lower() == "usd" and idx < len(official) and official[idx] is not None:
            try:
                oval = float(official[idx])
                if 1.0 <= oval <= 15.0:
                    rates.append({
                        "msg_id": msg_id,
                        "asset_key": "cbl_sell",
                        "label_ar": "الرسمي المركزي (بيع)",
                        "label_en": "CBL Official (Sell)",
                        "category": "official",
                        "unit": "LYD",
                        "price": round(oval, 4),
                        "timestamp_utc": ts_utc,
                        "timestamp_libya": ts_ly,
                        "source": "dollar2day",
                    })
            except (TypeError, ValueError):
                pass

    return rates


def fetch_dollar2day_api_history(range_name: str = "30d"):
    hdrs = _dollar2day_api_headers()
    if not hdrs:
        return []
    rates = []
    for code in DOLLAR2DAY_HISTORY_MAP.keys():
        url = f"{DOLLAR2DAY_API_URL}?file=libya-{code}-{range_name}"
        try:
            req = urllib.request.Request(url, headers=hdrs)
            raw = urllib.request.urlopen(req, timeout=15).read().decode("utf-8", errors="replace")
            data = json.loads(raw)
            rates.extend(parse_dollar2day_history(code, data))
        except Exception as exc:
            print(f"Dollar2Day API history error ({code}/{range_name}): {exc}", file=sys.stderr)
    return rates


def fetch_dollar2day_rates():
    # 1. Prefer official authenticated JSON API if DOLLAR2DAY_WIDGET_KEY or DOLLAR2DAY_API_TOKEN is set.
    hdrs = _dollar2day_api_headers()
    if hdrs:
        try:
            req = urllib.request.Request(f"{DOLLAR2DAY_API_URL}?file=rates-live", headers=hdrs)
            raw = urllib.request.urlopen(req, timeout=12).read().decode("utf-8", errors="replace")
            api_rates = parse_dollar2day_rates_live(json.loads(raw))
            if api_rates:
                return api_rates
        except Exception as exc:
            print(f"Dollar2Day JSON API fallback to HTML: {exc}", file=sys.stderr)

    # 2. Public HTML table fallback when no API key is configured.
    rates = []
    try:
        req = urllib.request.Request("https://dollar2day.com/", headers=HEADERS)
        page = urllib.request.urlopen(req, timeout=12).read().decode("utf-8", errors="replace")
        dt_utc = datetime.now(timezone.utc)
        ts_utc = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        ts_ly = (dt_utc + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S")
        msg_id = 800000000 + int(dt_utc.timestamp() // 60)
        tables = re.findall(r"<table[^>]*>(.*?)</table>", page, re.S)
        if not tables:
            return rates
        tbl = tables[1] if len(tables) >= 2 else tables[0]
        seen = set()
        for row in re.findall(r"<tr[^>]*>(.*?)</tr>", tbl, re.S):
            cells = [normalize_digits(strip_html(c)) for c in re.findall(r"<t[dh][^>]*>(.*?)</t[dh]>", row, re.S)]
            if len(cells) < 2:
                continue
            name = cells[0]
            m = re.search(r"(\d+(?:\.\d+)?)", cells[1])
            if not m:
                continue
            val = float(m.group(1))

            def add_d(key, ar, en, cat, v, lo, hi):
                if key in seen or not (lo <= v <= hi):
                    return
                seen.add(key)
                rates.append({
                    "msg_id": msg_id,
                    "asset_key": key,
                    "label_ar": ar,
                    "label_en": en,
                    "category": cat,
                    "unit": "LYD",
                    "price": round(v, 4),
                    "timestamp_utc": ts_utc,
                    "timestamp_libya": ts_ly,
                    "source": "dollar2day",
                })

            if "الدولار" in name:
                add_d("usd_cash", "الدولار كاش (الموازي)", "USD Cash (Parallel)", "currency", val, 3.0, 30.0)
                if len(cells) >= 3:
                    mo = re.search(r"(\d+(?:\.\d+)?)", cells[2])
                    if mo:
                        add_d("cbl_sell", "الرسمي المركزي (بيع)", "CBL Official (Sell)", "official", float(mo.group(1)), 1.0, 15.0)
            elif "اليورو" in name:
                add_d("eur", "اليورو", "Euro (EUR)", "currency", val, 3.0, 35.0)
            elif "الإسترليني" in name or "الاسترليني" in name:
                add_d("gbp", "الجنيه الإسترليني", "British Pound (GBP)", "currency", val, 4.0, 40.0)
            elif "التونسي" in name:
                add_d("tnd", "الدينار التونسي", "Tunisian Dinar", "currency", val, 0.5, 15.0)
            elif "السعودي" in name:
                add_d("sar", "الريال السعودي", "Saudi Riyal (SAR)", "currency", val, 0.5, 15.0)
            elif "الليرة" in name or "التركية" in name:
                add_d("try_lira", "الليرة التركية", "Turkish Lira", "currency", val, 0.01, 10.0)
    except Exception as exc:
        print(f"Dollar2Day error: {exc}", file=sys.stderr)
    return rates


def compute_check_premium(rates_dict):
    latest_cash = None
    latest_check = None
    for r in rates_dict.values():
        k = r.get("asset_key")
        if k == "usd_cash":
            if latest_cash is None or r["timestamp_utc"] > latest_cash["timestamp_utc"]:
                latest_cash = r
        elif k == "usd_check":
            if latest_check is None or r["timestamp_utc"] > latest_check["timestamp_utc"]:
                latest_check = r
    if not latest_cash or not latest_check:
        return None
    c_val = float(latest_cash["price"])
    k_val = float(latest_check["price"])
    if c_val <= 0 or k_val <= 0:
        return None
    ts_utc = max(latest_cash["timestamp_utc"], latest_check["timestamp_utc"])
    try:
        dt = datetime.fromisoformat(ts_utc.replace("Z", "+00:00")).astimezone(timezone.utc)
    except Exception:
        dt = datetime.now(timezone.utc)
    bucket_id = 700000000 + int(dt.timestamp() // 300)
    return {
        "msg_id": bucket_id,
        "asset_key": "check_premium",
        "label_ar": "علاوة الصكوك (الصك − الكاش)",
        "label_en": "Check Premium (Check - Cash)",
        "category": "currency",
        "unit": "LYD",
        "price": round(k_val - c_val, 3),
        "timestamp_utc": ts_utc,
        "timestamp_libya": (dt + timedelta(hours=2)).strftime("%Y-%m-%d %H:%M:%S"),
        "source": "derived",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, help="Output lydollar.json path")
    parser.add_argument("--pages", type=int, default=5)
    parser.add_argument("--backfill-since", default="", help="Optional ISO date e.g. 2020-01-01 to paginate backwards")
    parser.add_argument("--max-backfill-pages", type=int, default=800)
    parser.add_argument("--loop-minutes", type=int, default=0, help="Run 1-minute live polling loop for N minutes")
    parser.add_argument("--interval-seconds", type=int, default=60)
    parser.add_argument("--import-dollar2day-bundle", default="", help="Import pre-fetched Dollar2Day JSON bundle (rates_live + history)")
    parser.add_argument("--dollar2day-history-range", default="", help="Optional Dollar2Day API history range (7d/30d/90d/1y/all) when key is set")
    args = parser.parse_args()

    out_path = Path(args.out)
    existing_rates = {}
    existing_news = {}
    is_empty = True

    if out_path.exists():
        try:
            loaded = json.loads(out_path.read_text(encoding="utf-8"))
            for r in loaded.get("rates", []):
                r.setdefault("source", "lydollar")
                existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
            for n in loaded.get("news", []):
                existing_news[int(n["msg_id"])] = n
            is_empty = len(existing_rates) == 0
        except Exception as exc:
            print(f"Warning: could not parse existing file: {exc}", file=sys.stderr)

    def scrape_lydollar_pages(max_pages: int, start_before=None, stop_before_iso: str = ""):
        next_before = start_before
        lowest = start_before
        for page_idx in range(max_pages):
            url = f"{CHANNEL_URL}?before={next_before}" if next_before else CHANNEL_URL
            req = urllib.request.Request(url, headers=HEADERS)
            try:
                body = urllib.request.urlopen(req, timeout=20).read().decode("utf-8", errors="replace")
            except Exception as exc:
                print(f"Fetch error ({url}): {exc}", file=sys.stderr)
                break
            rates, news, oldest = parse_html(body)
            page_min_ts = None
            for r in rates:
                existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
                if page_min_ts is None or r["timestamp_utc"] < page_min_ts:
                    page_min_ts = r["timestamp_utc"]
            for n in news:
                existing_news[int(n["msg_id"])] = n
            if oldest is None or (lowest is not None and oldest >= lowest):
                break
            lowest = oldest
            next_before = oldest
            if stop_before_iso and page_min_ts and page_min_ts < stop_before_iso:
                break
            if page_idx > 0 and page_idx % 25 == 0:
                print(f"Backfill progress: page={page_idx} oldest_id={oldest} min_ts={page_min_ts} total_rates={len(existing_rates)}", flush=True)
                time.sleep(0.35)

    def collect_secondary():
        sec_rates, sec_news = fetch_almashhad_recent()
        sec_rates.extend(fetch_dollar2day_rates())

        ly_base = {}
        for r in existing_rates.values():
            if r.get("source") == "lydollar" and r.get("asset_key") in ("usd_cash", "usd_check"):
                prev = ly_base.get(r["asset_key"])
                if prev is None or r["timestamp_utc"] > prev["timestamp_utc"]:
                    ly_base[r["asset_key"]] = r

        for r in sec_rates:
            k = r["asset_key"]
            if k in ly_base and ly_base[k]["price"] > 0:
                # Only cross-check live points within 48h of the @lydollar baseline (never drop 2017-2025 history)
                try:
                    dt_r = datetime.fromisoformat(r["timestamp_utc"].replace("Z", "+00:00"))
                    dt_b = datetime.fromisoformat(ly_base[k]["timestamp_utc"].replace("Z", "+00:00"))
                    if abs((dt_r - dt_b).total_seconds()) <= 48 * 3600:
                        if abs(r["price"] - ly_base[k]["price"]) / ly_base[k]["price"] > 0.15:
                            continue
                except Exception:
                    pass
            existing_rates[(int(r["msg_id"]), k)] = r
        for n in sec_news:
            existing_news[int(n["msg_id"])] = n

        prem = compute_check_premium(existing_rates)
        if prem is not None:
            existing_rates[(int(prem["msg_id"]), prem["asset_key"])] = prem

    if args.import_dollar2day_bundle:
        bundle_path = Path(args.import_dollar2day_bundle)
        bundle = json.loads(bundle_path.read_text(encoding="utf-8"))
        imported = []
        if isinstance(bundle.get("rates_live"), dict):
            imported.extend(parse_dollar2day_rates_live(bundle["rates_live"]))
        hist_map = bundle.get("history") or {}
        if isinstance(hist_map, dict):
            for code, hpayload in hist_map.items():
                imported.extend(parse_dollar2day_history(code, hpayload))
        for r in imported:
            existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
        print(f"Imported Dollar2Day bundle: {len(imported)} rate points from {bundle_path.name}", flush=True)

    if args.dollar2day_history_range:
        api_hist = fetch_dollar2day_api_history(args.dollar2day_history_range)
        for r in api_hist:
            existing_rates[(int(r["msg_id"]), r["asset_key"])] = r
        if api_hist:
            print(f"Fetched Dollar2Day API history ({args.dollar2day_history_range}): {len(api_hist)} points", flush=True)

    if args.backfill_since:
        ly_ids = [int(r["msg_id"]) for r in existing_rates.values() if r.get("source") == "lydollar"]
        # Fetch latest 2 pages first, then continue backwards from oldest known ID
        scrape_lydollar_pages(2)
        start_from = min(ly_ids) if ly_ids else None
        scrape_lydollar_pages(
            args.max_backfill_pages,
            start_before=start_from,
            stop_before_iso=args.backfill_since,
        )
        collect_secondary()
    elif args.loop_minutes > 0:
        end_ts = time.time() + (args.loop_minutes * 60)
        iteration = 0
        while True:
            iteration += 1
            scrape_lydollar_pages(1 if iteration > 1 else max(1, args.pages))
            collect_secondary()
            if time.time() + args.interval_seconds > end_ts:
                break
            time.sleep(max(10, args.interval_seconds))
    else:
        pages_to_fetch = 15 if is_empty and args.pages < 15 else args.pages
        scrape_lydollar_pages(pages_to_fetch)
        collect_secondary()

    ordered_rates = sorted(existing_rates.values(), key=lambda x: (x["timestamp_utc"], x["msg_id"], x["asset_key"]))[-MAX_RATES:]
    ordered_news = sorted(existing_news.values(), key=lambda x: (x["timestamp_utc"], x["msg_id"]), reverse=True)[:MAX_NEWS]

    payload = {
        "source": "multi_source",
        "sources": ["@lydollar", "almashhadlibya.com", "dollar2day.com"],
        "updated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "rates_count": len(ordered_rates),
        "news_count": len(ordered_news),
        "rates": ordered_rates,
        "news": ordered_news,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    min_ts = ordered_rates[0]["timestamp_utc"] if ordered_rates else "-"
    max_ts = ordered_rates[-1]["timestamp_utc"] if ordered_rates else "-"
    print(f"Saved multi-source archive: {len(ordered_rates)} rates ({min_ts} .. {max_ts}), {len(ordered_news)} news items")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
