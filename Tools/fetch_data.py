#!/usr/bin/env python3
"""Downloads the source pages PetAtlas' data is built from into Tools/.cache/pages.

One request a second, and a page already in the cache isn't asked for
again (delete the cache folder, or pass --refresh, to get it all anew). Run from the repository root:

    python3 Tools/fetch_data.py --base-url "$PETATLAS_DATA_URL" [--refresh]

then build the data with: python3 -I Tools/build_data.py
"""
import argparse
import os
import re
import time
import urllib.parse
import urllib.request

CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".cache", "pages")
USER_AGENT = "Mozilla/5.0 (compatible; addon-data-builder)"
FIXED = ["", "abilities.php", "attackspeed.php", "browse.php", "gallery.php?id=available", "gallery.php?id=unavailable",
         "differences.php", "training.php", "search.php"]
FOLLOW = re.compile(r"""href=['"](?:/forever/)?((?:family|look|browse)\.php\?id=[^'"#&]+)""")


def cache_name(page):
    """The file a page is kept in: index.html, family.php_id=bat.html..."""
    return (re.sub(r"[^A-Za-z0-9_.=-]", "_", page.replace("?", "_")) or "index") + ".html"


def fetch(page, refresh, base_url):
    path = os.path.join(CACHE, cache_name(page))
    if os.path.exists(path) and not refresh:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(), False
    request = urllib.request.Request(base_url + page, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        html = response.read().decode("utf-8", errors="replace")
    with open(path, "w", encoding="utf-8") as f:
        f.write(html)
    return html, True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", required=True, help="Base URL of compatible Forever source pages")
    parser.add_argument("--refresh", action="store_true", help="Download pages again even when cached")
    args = parser.parse_args()
    source = urllib.parse.urlsplit(args.base_url)
    if source.scheme not in ("http", "https") or not source.netloc or source.query or source.fragment:
        parser.error("--base-url must be an HTTP(S) URL without a query or fragment")
    base_url = args.base_url.rstrip("/") + "/"
    os.makedirs(CACHE, exist_ok=True)
    queue, seen, downloaded, failed = list(FIXED), set(FIXED), 0, []
    while queue:
        page = queue.pop(0)
        try:
            html, fresh = fetch(page, args.refresh, base_url)
        except Exception as error:  # a page that's gone shouldn't stop the rest
            failed.append((page, str(error)))
            time.sleep(1)
            continue
        if fresh:
            downloaded += 1
            time.sleep(1)
        for link in FOLLOW.findall(html):
            link = urllib.parse.unquote(link).replace("&amp;", "&")
            link = urllib.parse.quote(link, safe="?=._-")
            if link not in seen:
                seen.add(link)
                queue.append(link)
    print(f"{len(seen)} pages, {downloaded} downloaded, {len(failed)} failed")
    for page, error in failed:
        print("  failed:", page, error)


if __name__ == "__main__":
    main()
