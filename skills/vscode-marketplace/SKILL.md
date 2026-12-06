---
name: vscode-marketplace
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

3. **Present the output**:
   - The script prints a compact JSON summary containing `displayName`, `extensionId`, `version`, `installs`, `updateCount`, `rating`, `ratingCount`, `lastUpdated`, and `url`.
   - Summarize the numbers clearly and concisely for the user (format large install counts with commas).
   - If the script returns an error JSON with a non-zero exit code, report the error message without retrying blindly.

4. **Reference**:
   - Only read `references/gallery-api.md` if you need to inspect or debug the underlying Marketplace gallery query payload or statistic keys.
