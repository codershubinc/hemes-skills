#!/usr/bin/env python3
"""Fetch VS Code Marketplace extension stats via the gallery query API."""

import argparse
from datetime import datetime
import json
import os
from pathlib import Path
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


def default_history_path() -> Path:
    """Return the default path for storing extension install history."""
    env_path = os.environ.get("HERMES_VSCODE_HISTORY_FILE")
    if env_path:
        return Path(env_path).expanduser()
    return Path(__file__).resolve().parent.parent / "data" / "history.json"


def load_history(history_path: Path) -> dict:
    """Load recorded extension install snapshots from JSON."""
    if not history_path.exists():
        return {}
    try:
        with history_path.open("r", encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def save_history(history_path: Path, history: dict) -> None:
    """Persist extension install snapshots to JSON."""
    history_path.parent.mkdir(parents=True, exist_ok=True)
    with history_path.open("w", encoding="utf-8") as f:
        json.dump(history, f, indent=2)


def compute_insights(entries: list) -> dict:
    """Compute install-growth insights from recorded snapshots."""
    if not entries:
        return {"totalChecks": 0}

    latest = entries[-1]
    first = entries[0]
    insights = {
        "totalChecks": len(entries),
        "checkedAt": latest["checkedAt"],
        "firstCheckedAt": first["checkedAt"],
        "deltaSinceFirst": latest["installs"] - first["installs"],
    }

    if len(entries) >= 2:
        prev = entries[-2]
        insights["previousCheckedAt"] = prev["checkedAt"]
        insights["previousInstalls"] = prev["installs"]
        insights["previousVersion"] = prev.get("version")
        insights["versionChanged"] = prev.get("version") != latest.get("version")
        insights["installDelta"] = latest["installs"] - prev["installs"]

        try:
            t_first = datetime.fromisoformat(first["checkedAt"])
            t_latest = datetime.fromisoformat(latest["checkedAt"])
            elapsed_days = (t_latest - t_first).total_seconds() / 86400.0
            if elapsed_days > 0:
                insights["avgDailyInstalls"] = round(
                    (latest["installs"] - first["installs"]) / elapsed_days, 2
                )
        except ValueError:
            pass
    else:
        insights["previousCheckedAt"] = None
        insights["previousInstalls"] = None
        insights["previousVersion"] = None
        insights["versionChanged"] = False
        insights["installDelta"] = 0

    return insights


def record_snapshot(history_path: Path, summary: dict) -> tuple:
    """Append the current install snapshot with date/time and return (insights, recent_history)."""
    history = load_history(history_path)
    ext_id = summary["extensionId"]
    entries = history.get(ext_id, [])
    if not isinstance(entries, list):
        entries = []

    snapshot = {
        "checkedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "version": summary.get("version"),
        "lastUpdated": summary.get("lastUpdated"),
        "installs": summary.get("installs", 0),
        "updateCount": summary.get("updateCount", 0),
        "rating": summary.get("rating"),
        "ratingCount": summary.get("ratingCount", 0),
    }
    entries.append(snapshot)
    history[ext_id] = entries
    save_history(history_path, history)
    return compute_insights(entries), entries[-5:]


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Fetch VS Code Marketplace stats as compact JSON."
    )
    parser.add_argument(
        "target",
        nargs="?",
        help="Extension ID (publisher.extension), Marketplace URL, or search query with --search.",
    )
    parser.add_argument(
        "--search",
        action="store_true",
        help="Search by keyword instead of exact publisher.extension lookup.",
    )
    parser.add_argument(
        "--history",
        action="store_true",
        help="Show recorded install history and insights for an extension ID without querying the API.",
    )
    parser.add_argument(
        "--history-file",
        type=Path,
        default=None,
        help="Custom JSON path for storing install history.",
    )
    parser.add_argument(
        "--no-record",
        action="store_true",
        help="Do not save this check to install history.",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=5,
        help="Maximum results to return when using --search or --history (default: 5).",
    )
    args = parser.parse_args()

    history_path = args.history_file or default_history_path()

    if args.history:
        history = load_history(history_path)
        limit = max(1, args.limit)
        if not args.target:
            if not history:
                print(json.dumps({"error": "No recorded install history found."}))
                return 1
            all_summary = {
                ext_id: {
                    "insights": compute_insights(entries),
                    "history": entries[-limit:],
                }
                for ext_id, entries in sorted(history.items())
                if isinstance(entries, list) and entries
            }
            print(json.dumps(all_summary, indent=2))
            return 0

        target = normalize_target(args.target)
        entries = history.get(target, [])
        if not entries:
            print(json.dumps({"error": f"No recorded history for '{target}'"}))
            return 1
        print(
            json.dumps(
                {
                    "extensionId": target,
                    "insights": compute_insights(entries),
                    "history": entries[-limit:],
                },
                indent=2,
            )
        )
        return 0

    if not args.target:
        parser.error("target is required unless --history is specified")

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
        if not args.no_record:
            insights, recent_history = record_snapshot(history_path, summary)
            summary["insights"] = insights
            summary["recentHistory"] = recent_history

    print(json.dumps(summary, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
