# MythicFriendRater (MFR) v1.2.0

Track, rate, and manage players across all WoW group content — Mythic+, dungeons, raids, arenas, and battlegrounds. Build your dream team, flag great players, avoid bad ones.

**Requires:** WoW 12.0 (Midnight) · Interface 120001

---

## Installation

1. Extract the `MythicFriendRater` folder into your AddOns directory:
   - **Windows:** `World of Warcraft\_retail_\Interface\AddOns\`
   - **Mac:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
2. Restart WoW or `/reload`
3. Confirm it's enabled in the AddOns list at character select

---

## Quick Start

- **Left-click** the minimap button (dragon icon) to open the player list
- **Right-click** the minimap button to open Settings
- Complete any group content — a rating popup appears automatically after you leave
- Right-click any player's portrait to rate them directly

---

## Features

### Environment-Aware Ratings
Every rating is scoped to a content type. The same player can have separate ratings for M+, dungeons, raids, arenas, and battlegrounds. Ratings, notes, favorites, and blacklists are all per-environment.

### Automatic Tracking
When you run group content, MFR records:
- **M+:** Dungeon, key level, timed/depleted, completion time, deaths, party roles, RaiderIO scores
- **Dungeons/Raids:** Instance name, difficulty, date, party roles
- **Arenas/BGs:** Environment type, date, party members

Party snapshots are additive — players who leave mid-run are still captured.

### Post-Run Rating Popup
After leaving an instance (or completing an M+ key), a compact popup shows each party member with:
- 5-star rating (click to rate, saves instantly)
- Favorite / Blacklist buttons
- Pre-fills existing data if you've seen the player before

Popup timing and per-environment toggles are configurable in Settings.

### Main Player List (`/mfr`)
A searchable, sortable browser of every player you've rated:
- **Search** by name, realm, or notes
- **Filter** by status, role, environment, and minimum key level
- **Sort** any column (rating, name, runs, last run, best key, status, role, env)
- **Click a row** for the detail panel: full run history, edit rating/notes, whisper, invite, remove
- Only players you've actively rated, favorited, blacklisted, or noted appear — encounter-only records stay hidden

### Tooltips
Hover over any player (unit frame or character model in the world) to see MFR data injected into the native tooltip:
- Rating, favorite/blacklist status per environment
- Run count, highest key, notes

### Right-Click Menus
Right-click any player portrait (party, target, focus, raid frames):
- **In an instance:** Rate, favorite, blacklist, or view detail for the current environment
- **In the open world:** Choose which environment to rate them under (M+, Dungeon, Raid, Arena, BG), plus see any existing ratings at a glance

### Recent Encounters Panel
Click "Recent" in the main window to browse your last 50 group runs, organized by instance with environment-colored headers. Rate, favorite, or blacklist directly from the encounter history.

### LFG Integration
When reviewing Group Finder applicants:
- Tooltip shows your stored rating, status, and run data
- Colored sidebar indicators on applicant entries (green = favorite, red = blacklisted, blue = rated)
- Star ratings displayed inline

### Settings Panel
Right-click the minimap button or use `/mfr config`:
- Toggle auto-popup per environment (M+, dungeon, raid, arena, BG)
- Adjust popup delay
- Toggle tooltip and LFG indicator display
- Configure auto-prune (unrated neutral players removed after N days; rated/fav/blacklisted players kept forever)
- Data management: export, import, purge

### RaiderIO Integration (Optional)
If RaiderIO is installed, player scores are captured during runs and displayed in tooltips and the detail panel with RaiderIO's color tiers.

### Export / Import
Export all player data as text. Import from friends who use MFR with merge or overwrite options. Backward-compatible with older export formats.

---

## Slash Commands

| Command | Description |
|---------|-------------|
| `/mfr` | Toggle the main player list |
| `/mfr config` | Open Settings |
| `/mfr export` | Export player data |
| `/mfr import` | Import player data |
| `/mfr minimap` | Toggle minimap button |
| `/mfr help` | Show command list |

`/mb` also works as a shorthand.

---

## Data Storage

All data is stored per-account in WoW SavedVariables (`MythicFriendRaterDB`). Player records use an environment-aware v2 schema — each player has independent data per content type.

Auto-prune runs on login: unrated neutral players are removed after a configurable number of days (default 10). Players with a rating, favorite, or blacklist status are kept indefinitely.

---

## Known Limitations

- **LFG applicant hooks** may need adjustment if Blizzard changes the Group Finder frame hierarchy in future patches. Fails silently if incompatible.
- **Star textures** use `Interface\COMMON\ReputationStar` — functional but not classic 5-point stars.
- **Online status** cannot be checked for non-friends (WoW API limitation).

---

## Feedback & Issues

This is a beta release. If you encounter bugs, please report them on the CurseForge project page with any error messages from BugSack/BugGrabber if available.
