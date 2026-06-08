# MythicFriendRater (MFR) - WoW Addon (v1.0.0)
## Your Mythic+ Social Network

Track, rate, and manage every player you run Mythic+ dungeons with. Build your M+ dream team, avoid toxic players, and never forget a great run.

**Target:** WoW 12.0.5 (Midnight)

---

## Installation

1. Extract the `MythicFriendRater` folder from the zip
2. Place it in your WoW AddOns directory:
   - **Windows:** `World of Warcraft\_retail_\Interface\AddOns\`
   - **Mac:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
3. Restart WoW or type `/reload` if already in-game
4. Ensure "MythicFriendRater" is checked in your AddOns list at the character select screen

---

## Slash Commands

| Command | Description |
|---------|-------------|
| `/mfr` | Toggle the main player list window |
| `/mfr export` | Export your favorites/blacklist as shareable text |
| `/mfr import` | Import shared favorites/blacklist data |
| `/mfr config` | View current settings |
| `/mfr minimap` | Toggle minimap button visibility |
| `/mfr help` | Show command list |

> `/mb` also works as a shorthand alias for `/mfr`.

---

## Features

### Minimap Button
A draggable minimap button provides quick access:
- **Left-click** to toggle the main player list
- **Right-click** to show slash commands
- **Drag** to reposition around the minimap edge
- Tooltip shows total tracked player count
- Toggle visibility with `/mfr minimap`

### Automatic Run Tracking
When you complete a Mythic+ dungeon, MythicFriendRater automatically records:
- Dungeon name, key level, timed/depleted status
- Completion time, death count
- Each party member's class, role, and M+ score (via RaiderIO if installed)

### Post-Run Rating Dialog
~3 seconds after a M+ completion, a dialog appears showing each party member with:
- **5-star hover rating** — hover over stars and click to rate
- **Favorite / Blacklist buttons** — one-click to flag players
- **Notes field** — add quick impressions
- Pre-fills existing data if you've run with the player before

### Main Player List (`/mfr`)
A searchable, filterable, sortable browser of everyone you've tracked:
- **Search** by name, realm, or notes content
- **Filter** by status (All / Favorites / Blacklisted / Neutral) and role (Tank / Healer / DPS)
- **Sort** by clicking column headers: Name, Rating, Status, Best Key, Runs, Last Run
- **Click a row** to see full run history, edit notes, whisper, or invite
- Favorites highlighted green, blacklisted players highlighted red

### LFG Integration
When reviewing applicants in the Group Finder:
- **Tooltip enhancement** — hover over any applicant to see your stored rating, notes, and run history
- **Visual indicators** — colored left-border on applicant entries:
  - 🟢 Green = Favorite
  - 🔴 Red = Blacklisted
  - 🔵 Blue = Previously rated
- Star ratings displayed inline on applicant rows

### Right-Click Menu
Right-click any player's unit frame (party member, target, focus, raid) to see:
- **Rate Player** — opens a quick rating dialog
- **Add to Favorites / Blacklist** — one-click status change
- **View in MythicFriendRater** — opens their full history
- Current rating and status displayed if the player is already tracked

### RaiderIO Integration (Optional)
If you have the RaiderIO addon installed:
- Player M+ scores are automatically captured during runs
- Live score lookups in tooltips and the detail panel
- Score colors match RaiderIO's tier system
- Works without RaiderIO too — just won't show external scores

### Export / Import
- **Export** your favorites and blacklist as a text string
- **Import** data from friends who also use MythicFriendRater
- Option to overwrite or preserve existing data during import

---

## File Structure

```
MythicFriendRater/
├── MythicFriendRater.toc  -- Addon metadata & load order
├── Core.lua           -- Initialization, constants, utilities, slash commands
├── Database.lua       -- Data model, SavedVariables, CRUD, filtering, export/import logic
├── StarWidget.lua     -- Reusable 5-star hover rating UI component
├── RatingDialog.lua   -- Post-run rating popup (multi-player and single-player modes)
├── MainFrame.lua      -- Main player list browser with search/filter/sort/detail panel
├── LFGIntegration.lua -- GameTooltip hooks, LFG applicant overlays
├── UnitMenus.lua      -- Right-click context menu integration (Menu.ModifyMenu API)
├── ExportImport.lua   -- Export/import dialog UI
└── Events.lua         -- Game event handlers, M+ detection, party snapshots
```

---

## Data Storage

All data is stored in `MythicFriendRaterDB` (WoW SavedVariables, per-account). Each player record includes:
- Name, realm, class
- Your rating (1-5 stars), status (favorite/blacklist/neutral), notes
- Full run history: dungeon, key level, timed, time, deaths, date, their role, their score
- Computed: highest key together, total runs, last run date, roles seen

---

## Known Limitations & Future Work

- **Online status**: Cannot check if non-friends are online (WoW API limitation). Removed from v1.0 scope.
- **LFG visual indicators**: The ScrollBox hooking may need adjustment depending on Blizzard's LFG frame structure in 12.0.5. Test and iterate.
- **Star textures**: Uses `auctionhouse-icon-favorite` atlas with vertex coloring. If it doesn't render on your client, the fallback `ReputationStar` texture is used.
- **API compatibility**: Handles both `GetChallengeCompletionInfo()` (12.0+) and legacy `GetCompletionInfo()`.
- **C_PlayerInfo.GetPlayerMythicPlusRatingSummary**: Used for in-game M+ scores; wrapped safely in case of API changes.

### Potential Future Features
- Settings panel UI (auto-prompt toggle, tooltip toggles)
- Addon-to-addon sync via `C_ChatInfo.SendAddonMessage` (share blacklists in real-time with party members)
- Season-based filtering of run history
- Keybind support for opening the main frame
