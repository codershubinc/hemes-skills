#!/usr/bin/env python3
"""Fetch VS Code Marketplace extension stats via the gallery query API."""

import argparse
import json
import sys
import urllib.error
import urllib.parse
import urllib.request

GALLERY_URL = (
    "https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery"
)
HEADERS = {
    "Accept": "application/json;api-version=3.0-preview.1",
    "Content-Type": "application/json",
    "User-Agent": "hermes-vscode-marketplace-skill/1.0",
}
# Flags: IncludeVersions (0x1) | IncludeLatestVersionOnly (0x200) | IncludeStatistics (0x100)
QUERY_FLAGS = 0x1 | 0x100 | 0x200


def normalize_target(raw: str) -> str:
    """Extract publisher.extension from a raw ID or Marketplace URL."""
    if raw.startswith(("http://", "https://")):
        parsed = urllib.parse.urlparse(raw)
        params = urllib.parse.parse_qs(parsed.query)
        item_name = params.get("itemName")
        if item_name:
            return item_name[0].strip()
    return raw.strip()


def query_marketplace(filter_type: int, value: str, page_size: int = 5) -> dict:
    """Send a POST query to the VS Code Marketplace gallery endpoint."""
    payload = {
        "filters": [
            {
                "criteria": [
                    {"filterType": 8, "value": "Microsoft.VisualStudio.Code"},
                    {"filterType": filter_type, "value": value},
                ],
                "pageNumber": 1,
                "pageSize": page_size,
                "sortBy": 0,
                "sortOrder": 0,
            }
        ],
        "assetTypes": [],
        "flags": QUERY_FLAGS,
    }
    req = urllib.request.Request(
        GALLERY_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers=HEADERS,
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode("utf-8"))


def summarize_extension(ext: dict) -> dict:
    """Extract compact stats from a raw Marketplace extension object."""
    publisher = ext.get("publisher", {}).get("publisherName", "")
    name = ext.get("extensionName", "")
    extension_id = f"{publisher}.{name}" if publisher and name else name

    versions = ext.get("versions") or []
    latest_version = versions[0].get("version") if versions else None
    last_updated = versions[0].get("lastUpdated") if versions else ext.get("lastUpdated")

    stats = {
        item["statisticName"]: item["value"]
        for item in (ext.get("statistics") or [])
        if "statisticName" in item and "value" in item
    }

    installs = int(stats.get("install", 0))
    update_count = int(stats.get("updateCount", 0))
    weighted_rating = stats.get("weightedRating")
    rating_count = int(stats.get("ratingCount", 0))

    return {
        "extensionId": extension_id,
        "displayName": ext.get("displayName", extension_id),
        "version": latest_version,
        "installs": installs,
        "updateCount": update_count,
        "rating": round(weighted_rating, 2) if weighted_rating is not None else None,
        "ratingCount": rating_count,
        "lastUpdated": last_updated,
        "url": f"https://marketplace.visualstudio.com/items?itemName={extension_id}",
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Fetch VS Code Marketplace stats as compact JSON."
    )
    parser.add_argument(
        "target",
        help="Extension ID (publisher.extension), Marketplace URL, or search query with --search.",
    )
    parser.add_argument(
        "--search",
        action="store_true",
        help="Search by keyword instead of exact publisher.extension lookup.",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=5,
        help="Maximum results to return when using --search (default: 5).",
    )
    args = parser.parse_args()

    target = normalize_target(args.target)
    filter_type = 10 if args.search else 7
    page_size = max(1, min(args.limit, 25)) if args.search else 1

    try:
        data = query_marketplace(filter_type, target, page_size=page_size)
    except urllib.error.HTTPError as exc:
        print(json.dumps({"error": f"HTTP {exc.code}: {exc.reason}"}))
        return 1
    except urllib.error.URLError as exc:
        print(json.dumps({"error": f"Network error: {exc.reason}"}))
        return 1
    except Exception as exc:  # noqa: BLE001
        print(json.dumps({"error": str(exc)}))
        return 1

    results = data.get("results") or []
    extensions = results[0].get("extensions", []) if results else []

    if not extensions:
        print(json.dumps({"error": f"No extension found for '{target}'"}))
        return 1

    if args.search:
        summary = [summarize_extension(ext) for ext in extensions]
    else:
        summary = summarize_extension(extensions[0])

    print(json.dumps(summary, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
