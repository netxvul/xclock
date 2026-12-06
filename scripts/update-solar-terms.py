#!/usr/bin/env python3
"""Builds Sources/xclock/Resources/solar_terms.json from the Hong Kong Observatory's
Gregorian-Lunar Calendar Conversion Tables (1901-2100).

Source: https://www.hko.gov.hk/en/gts/time/conversion.htm
Each year's table is https://www.hko.gov.hk/en/gts/time/calendar/text/files/T<year>e.txt
and lists the solar term of each day in Hong Kong time (UTC+8, same as Beijing time).

Usage: scripts/update-solar-terms.py <cache-dir>
The yearly tables are downloaded into <cache-dir> (files already there are reused).
"""
import json
import os
import re
import sys
import urllib.request

FIRST_YEAR, LAST_YEAR = 1901, 2100
URL = "https://www.hko.gov.hk/en/gts/time/calendar/text/files/T{year}e.txt"

# HKO English names, in the order they occur within a Gregorian year.
ORDER = [
    ("Moderate Cold", "小寒"), ("Severe Cold", "大寒"), ("Spring Commences", "立春"),
    ("Spring Showers", "雨水"), ("Insects Waken", "惊蛰"), ("Vernal Equinox", "春分"),
    ("Bright & Clear", "清明"), ("Corn Rain", "谷雨"), ("Summer Commences", "立夏"),
    ("Corn Forms", "小满"), ("Corn on Ear", "芒种"), ("Summer Solstice", "夏至"),
    ("Moderate Heat", "小暑"), ("Great Heat", "大暑"), ("Autumn Commences", "立秋"),
    ("End of Heat", "处暑"), ("White Dew", "白露"), ("Autumnal Equinox", "秋分"),
    ("Cold Dew", "寒露"), ("Frost", "霜降"), ("Winter Commences", "立冬"),
    ("Light Snow", "小雪"), ("Heavy Snow", "大雪"), ("Winter Solstice", "冬至"),
]
EN_TO_INDEX = {en: i for i, (en, _) in enumerate(ORDER)}
DATE_LINE = re.compile(r"^(\d{4})/(\d{1,2})/(\d{1,2})\s")


def table_text(cache_dir, year):
    path = os.path.join(cache_dir, f"T{year}e.txt")
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        with urllib.request.urlopen(URL.format(year=year), timeout=30) as resp:
            data = resp.read()
        with open(path, "wb") as f:
            f.write(data)
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def terms_for_year(text, year):
    days = [None] * 24
    for line in text.splitlines():
        m = DATE_LINE.match(line)
        if not m or int(m.group(1)) != year:
            continue
        last = re.split(r"\s{2,}", line.strip())[-1]
        if last in EN_TO_INDEX:
            i = EN_TO_INDEX[last]
            if days[i] is not None:
                sys.exit(f"{year}: {last} appears twice")
            days[i] = f"{int(m.group(2)):02d}{int(m.group(3)):02d}"
    if None in days:
        missing = [ORDER[i][1] for i, d in enumerate(days) if d is None]
        sys.exit(f"{year}: missing {missing}")
    if days != sorted(days):
        sys.exit(f"{year}: terms out of order {days}")
    return days


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    cache_dir = sys.argv[1]
    os.makedirs(cache_dir, exist_ok=True)

    years = {}
    for year in range(FIRST_YEAR, LAST_YEAR + 1):
        years[str(year)] = terms_for_year(table_text(cache_dir, year), year)

    payload = {
        "source": "Hong Kong Observatory, Gregorian-Lunar Calendar Conversion Table "
                  "(https://www.hko.gov.hk/en/gts/time/conversion.htm), UTC+8",
        "names": [zh for _, zh in ORDER],
        "years": years,
    }
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "Sources", "xclock", "Resources", "solar_terms.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"Wrote {out}: {len(years)} years, {24 * len(years)} terms")


if __name__ == "__main__":
    main()
