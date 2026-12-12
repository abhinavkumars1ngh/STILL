#!/usr/bin/env python3
"""
Fetches CC / Public Domain 500px reference photographs from Wikimedia Commons
for every heritage camera in assets/catalogs/cameras.json that does not yet
have a bundled photo in assets/cameras/.

Preserves all existing entries in assets/cameras/credits.json and generates
lib/core/catalog/camera_photo_ids.dart with the verified set of bundled photo IDs.
"""

from __future__ import annotations

import concurrent.futures
import html
import json
import re
import time
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CAMERAS_JSON = ROOT / "assets/catalogs/cameras.json"
ASSETS_DIR = ROOT / "assets/cameras"
CREDITS_JSON = ASSETS_DIR / "credits.json"
PHOTO_IDS_DART = ROOT / "lib/core/catalog/camera_photo_ids.dart"

UA = "STILLCameraApp/1.5 (https://github.com/abhinavkumars1ngh/STILL; offline-camera-reference)"
API = "https://commons.wikimedia.org/w/api.php"

FREE_LICENSE_HINTS = ("cc", "public domain", "pd", "gfdl", "bsd", "mit", "zero")
SKIP_TITLE_WORDS = (
    "logo", "manual", "diagram", "patent", "brochure", "advert", "ad ", "box",
    "taken with", "shot on", "shot with", "sample", "lens cap", "battery",
    "strap", "case only", "user guide", "circuit", "chart",
)


def strip_html(s: str) -> str:
    return re.sub(r"<[^>]+>", "", html.unescape(s or "")).strip()


def api_get(params: dict) -> dict:
    url = API + "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=18) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=22) as resp:
        return resp.read()


def score_candidate(title: str, model_name: str, short_name: str) -> int:
    tl = title.lower()
    if not (tl.endswith(".jpg") or tl.endswith(".jpeg")):
        return -1000
    for bad in SKIP_TITLE_WORDS:
        if bad in tl:
            return -500
    tokens = [t for t in re.split(r"[\s/\-&×]+", model_name.lower()) if len(t) >= 2]
    short_tokens = [t for t in re.split(r"[\s/\-&×]+", short_name.lower()) if len(t) >= 2]
    score = 0
    for tok in tokens:
        if tok in tl:
            score += 20
    for tok in short_tokens:
        if tok in tl:
            score += 25
    if "camera" in tl:
        score += 10
    if "front" in tl or "body" in tl:
        score += 8
    return score


def find_photo_for_camera(cam: dict) -> tuple[str, dict | None]:
    cid = cam["id"]
    model = cam["modelName"]
    short = cam["shortModelName"]

    alt_model = model.replace("Fujifilm ", "Fuji ").replace("/", "").replace(" Digital", "")
    queries = [
        f'"{model}" camera filetype:bitmap',
        f"{model} filetype:bitmap",
        f"{alt_model} filetype:bitmap",
        f"{model}",
        f"{alt_model}",
    ]
    # Verified common Wikimedia Commons aliases for specific classic cameras
    aliases = {
        "olympus_mjuii": "Olympus Stylus Epic",
        "olympus_mju": "Olympus Stylus",
        "hassy_205fcc": "Hasselblad 205",
        "hassy_205tcc": "Hasselblad 205TCC",
        "hassy_500elm": "Hasselblad 500EL",
        "hassy_2000fcm": "Hasselblad 2000FC",
        "hassy_903swc": "Hasselblad SWC",
        "hassy_905swc": "Hasselblad 905 SWC",
        "fuji_gw690iii": "Fuji GW690",
        "fuji_gsw690iii": "Fuji GSW690",
        "fuji_ga645": "Fuji GA645",
        "fuji_ga645zi": "Fuji GA645",
        "fuji_gs645s": "Fuji GS645",
        "fuji_gf670": "Fuji GF670",
        "fuji_klasse": "Fuji Klasse",
        "fuji_klasse_w": "Fuji Klasse",
        "fuji_natura_classica": "Fuji Natura",
        "fuji_gfx50sii": "Fujifilm GFX 50S",
        "leica_m11p": "Leica M11",
        "lomo_horizon_perfekt": "Horizon camera",
        "rollei_6008": "Rolleiflex 6008",
        "rollei_28c": "Rolleiflex 2.8",
        "yashica_t5": "Yashica T4",
    }
    if cid in aliases:
        queries.append(aliases[cid])
    best_title = None
    best_score = -100

    for q in queries:
        try:
            res = api_get({
                "action": "query",
                "format": "json",
                "list": "search",
                "srnamespace": "6",
                "srlimit": "8",
                "srsearch": q,
            })
        except Exception:
            time.sleep(0.5)
            continue
        for item in res.get("query", {}).get("search", []):
            title = item.get("title", "")
            sc = score_candidate(title, model, short)
            if sc > best_score:
                best_score = sc
                best_title = title
        if best_score >= 45:
            break

    if not best_title or best_score < 20:
        return cid, None

    try:
        info_res = api_get({
            "action": "query",
            "format": "json",
            "titles": best_title,
            "prop": "imageinfo",
            "iiprop": "url|extmetadata|mime|size",
            "iiurlwidth": "500",
        })
        pages = info_res.get("query", {}).get("pages", {})
        page = next(iter(pages.values()), None)
        if not page or "imageinfo" not in page:
            return cid, None
        ii = page["imageinfo"][0]
        thumb_url = ii.get("thumburl") or ii.get("url")
        if not thumb_url:
            return cid, None
        meta = ii.get("extmetadata", {})
        lic = strip_html(meta.get("LicenseShortName", {}).get("value", ""))
        lic_url = strip_html(meta.get("LicenseUrl", {}).get("value", ""))
        author = strip_html(meta.get("Artist", {}).get("value", "")) or "Wikimedia Commons contributor"
        if not any(h in lic.lower() for h in FREE_LICENSE_HINTS):
            return cid, None

        data = download_bytes(thumb_url)
        # Verify real JPEG image (> 3 KB, starts with FF D8 FF)
        if len(data) < 3000 or data[:3] != b"\xff\xd8\xff":
            return cid, None

        out_path = ASSETS_DIR / f"{cid}.jpg"
        out_path.write_bytes(data)

        clean_title = best_title.replace("File:", "", 1)
        source_url = "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(best_title.replace(" ", "_"))
        credit = {
            "asset": f"assets/cameras/{cid}.jpg",
            "title": clean_title,
            "author": author[:120],
            "license": lic or "CC BY-SA",
            "licenseUrl": lic_url or "https://creativecommons.org/licenses/by-sa/4.0/",
            "source": source_url,
            "imageUrl": thumb_url,
        }
        return cid, credit
    except Exception:
        return cid, None


def main() -> None:
    cameras = json.loads(CAMERAS_JSON.read_text(encoding="utf-8"))["cameras"]
    credits = json.loads(CREDITS_JSON.read_text(encoding="utf-8")) if CREDITS_JSON.exists() else {}

    missing = [c for c in cameras if c["id"] not in credits or not (ASSETS_DIR / f"{c['id']}.jpg").exists()]
    print(f"Total cameras: {len(cameras)} | Already bundled: {len(cameras) - len(missing)} | Fetching: {len(missing)}")

    fetched = 0
    failed = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
        futures = {ex.submit(find_photo_for_camera, c): c for c in missing}
        for fut in concurrent.futures.as_completed(futures):
            cam = futures[fut]
            cid, credit = fut.result()
            if credit:
                credits[cid] = credit
                fetched += 1
            else:
                failed.append(cid)

    # Keep only entries whose file actually exists on disk
    valid_credits = {
        k: v for k, v in sorted(credits.items())
        if (ASSETS_DIR / f"{k}.jpg").exists()
    }
    CREDITS_JSON.write_text(json.dumps(valid_credits, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    ids_sorted = sorted(valid_credits.keys())
    dart_lines = [
        "// GENERATED BY tool/fetch_camera_photos.py — DO NOT EDIT BY HAND.",
        "",
        "/// Camera IDs that have a verified, CC/PD-licensed reference photograph",
        "/// bundled offline in `assets/cameras/<id>.jpg` with attribution in",
        "/// `assets/cameras/credits.json`.",
        "const Set<String> bundledCameraPhotoIds = {",
    ]
    for cid in ids_sorted:
        dart_lines.append(f"  '{cid}',")
    dart_lines.append("};")
    dart_lines.append("")
    PHOTO_IDS_DART.write_text("\n".join(dart_lines), encoding="utf-8")

    print(f"Fetched {fetched} new photos. Total bundled photos: {len(valid_credits)} / {len(cameras)}.")
    if failed:
        print(f"Remaining silhouette fallback ({len(failed)}): {', '.join(sorted(failed)[:20])}")


if __name__ == "__main__":
    main()
