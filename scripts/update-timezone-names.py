#!/usr/bin/env python3
"""Builds Sources/xclock/Resources/timezone_names.json: every IANA time zone with its Chinese and
English city name and its country, so the "Add Time Zone" list can show and search all of them.

Sources:
- Unicode CLDR (https://github.com/unicode-org/cldr-json):
  cldr-dates-full/main/{zh,en}/timeZoneNames.json for city names ("exemplarCity"),
  cldr-bcp47/bcp47/timezone.json for which identifiers are aliases of the same zone.
- The IANA zone.tab shipped with macOS (/usr/share/zoneinfo/zone.tab) for each zone's country.

Usage: scripts/update-timezone-names.py <cache-dir>
"""
import json
import os
import sys
import urllib.request

CLDR = "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/"
FILES = {
    "zh.json": CLDR + "cldr-dates-full/main/zh/timeZoneNames.json",
    "en.json": CLDR + "cldr-dates-full/main/en/timeZoneNames.json",
    "bcp47tz.json": CLDR + "cldr-bcp47/bcp47/timezone.json",
}
ZONE_TAB = "/usr/share/zoneinfo/zone.tab"
REGIONS = ("Africa/", "America/", "Antarctica/", "Arctic/", "Asia/", "Atlantic/",
           "Australia/", "Europe/", "Indian/", "Pacific/")


def load(cache_dir, name):
    path = os.path.join(cache_dir, name)
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        with urllib.request.urlopen(FILES[name], timeout=60) as resp:
            data = resp.read()
        with open(path, "wb") as f:
            f.write(data)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def exemplar_cities(doc, lang):
    zones = doc["main"][lang]["dates"]["timeZoneNames"]["zone"]
    out = {}

    def walk(node, prefix):
        for key, value in node.items():
            if not isinstance(value, dict):
                continue
            if "exemplarCity" in value:
                out[prefix + key] = value["exemplarCity"]
            else:
                walk(value, prefix + key + "/")

    walk(zones, "")
    return out


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    cache_dir = sys.argv[1]
    os.makedirs(cache_dir, exist_ok=True)

    zh = exemplar_cities(load(cache_dir, "zh.json"), "zh")
    en = exemplar_cities(load(cache_dir, "en.json"), "en")
    groups = load(cache_dir, "bcp47tz.json")["keyword"]["u"]["tz"]

    country = {}
    with open(ZONE_TAB, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            parts = line.rstrip("\n").split("\t")
            country[parts[2]] = parts[0]

    zones = []
    for key, value in sorted(groups.items()):
        if not isinstance(value, dict) or "_alias" not in value or value.get("_deprecated"):
            continue
        ids = value["_alias"].split()
        regional = [i for i in ids if i.startswith(REGIONS)]
        if not regional:
            continue  # Etc/GMT+5, EST5EDT and the like
        # The identifier in zone.tab is the current canonical one (e.g. Asia/Kolkata, not Asia/Calcutta).
        canonical = next((i for i in regional if i in country), regional[0])
        others = [i for i in ids if i != canonical]
        zh_city = next((zh[i] for i in ids if i in zh), None)
        en_city = next((en[i] for i in ids if i in en), None) or canonical.split("/")[-1].replace("_", " ")
        cc = next((country[i] for i in ids if i in country), "")
        if not zh_city:
            zh_city = en_city
        zones.append([canonical, others, zh_city, en_city, cc])

    payload = {
        "source": "Unicode CLDR exemplar cities and BCP 47 time zone aliases; IANA zone.tab countries",
        "zones": zones,
    }
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "Sources", "xclock", "Resources", "timezone_names.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"Wrote {out}: {len(zones)} zones")


if __name__ == "__main__":
    main()
