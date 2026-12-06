# VS Code Marketplace Gallery API Reference

The VS Code Marketplace exposes an internal gallery query endpoint used by the VS Code client and web UI.

## Endpoint

- **Method**: `POST`
- **URL**: `https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery`
- **Required Headers**:
  - `Accept: application/json;api-version=3.0-preview.1`
  - `Content-Type: application/json`

## Request Criteria (`filterType`)

| `filterType` | Meaning | Example `value` |
| --- | --- | --- |
| `7` | Exact extension ID | `esbenp.prettier-vscode` |
| `8` | Installation target | `Microsoft.VisualStudio.Code` |
| `10` | Free-text search | `prettier` |

## Request Flags

Bitmask values combined in `flags`:

| Flag | Hex | Description |
| --- | --- | --- |
| `IncludeVersions` | `0x1` | Include extension version metadata |
| `IncludeStatistics` | `0x100` | Include install, update, and rating statistics |
| `IncludeLatestVersionOnly` | `0x200` | Return only the most recent version entry |

`QUERY_FLAGS = 0x1 | 0x100 | 0x200` (`769`) keeps the response compact.

## Statistics Keys (`statistics[]`)

| `statisticName` | Description |
| --- | --- |
| `install` | Total unique installs |
| `updateCount` | Total extension updates |
| `weightedRating` | Weighted average star rating (0–5) |
| `ratingCount` | Total number of user ratings |
| `averagerating` | Unweighted average rating |
