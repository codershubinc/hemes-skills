---
name: vscode-marketplace
version: 1.1.0
author: codershubinc
description: Check total installs, latest version, and user ratings for a VS Code Marketplace extension using a local helper script.
tags:
  - vscode
  - marketplace
  - extensions
  - analytics
required_toolsets:
  - terminal
---

# VS Code Marketplace Stats

Use this skill whenever the user asks for install counts, version info, or ratings for a Visual Studio Code extension.

## Instructions

1. **Identify the extension identifier**:
   - VS Code extensions use the format `publisher.extension-name` (for example, `esbenp.prettier-vscode` or `ms-python.python`).
   - If the user provides a Marketplace URL (`https://marketplace.visualstudio.com/items?itemName=publisher.extension`), extract the `itemName` query parameter.
   - If the user only provides a search term or partial name, pass `--search` to the helper script.

2. **Run the local helper script** via the terminal tool (do **not** fetch the Marketplace HTML page directly into your context):

   ```bash
   python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py <publisher.extension>
   ```

   Or to search by keyword:

   ```bash
   python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py --search "<query>"
   ```

   Or to view stored install history and growth insights without hitting the network (omit the extension ID to view all tracked extensions):

   ```bash
   python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py <publisher.extension> --history --limit 10
   python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py --history
   ```

3. **Present the output**:
   - The script automatically records each lookup's install count with a date/time timestamp in `data/history.json` and returns a compact JSON summary containing `displayName`, `extensionId`, `version`, `installs`, `updateCount`, `rating`, `ratingCount`, `lastUpdated`, `url`, `insights` (`installDelta`, `deltaSinceFirst`, `avgDailyInstalls`, `totalChecks`, `previousCheckedAt`, `previousVersion`, `versionChanged`), and `recentHistory` (last 5 stored snapshots).
   - Summarize the numbers clearly and concisely for the user (format large install counts with commas), and highlight install growth insights when `insights.totalChecks >= 2`.
   - If the script returns an error JSON with a non-zero exit code, report the error message without retrying blindly.

4. **Reference**:
   - Only read `references/gallery-api.md` if you need to inspect or debug the underlying Marketplace gallery query payload or statistic keys.
