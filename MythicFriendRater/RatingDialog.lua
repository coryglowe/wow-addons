----------------------------------------------------------------------
-- MFR - RatingDialog.lua
-- Compact post-run rating popup, environment-aware.
-- One row per player: role icon | name | 5 stars | fav | blacklist
-- Every click saves immediately. Close dismisses without obligation.
-- Supports scrolling for large groups (raids).
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local DIALOG_WIDTH = 380
local ROW_HEIGHT = 30
local ROW_SPACING = 2
local PADDING = 10
local HEADER_HEIGHT = 28   -- space for title bar above content
local MAX_VISIBLE_ROWS = 14 -- cap before scrolling kicks in

----------------------------------------------------------------------
-- Create the popup frame
----------------------------------------------------------------------

local function CreateRatingDialog()
    local frame = CreateFrame("Frame", "MFRRatingDialog", UIParent, "BackdropTemplate")
    frame:SetSize(DIALOG_WIDTH, 100)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -180)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)

    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true, tileSize = 16, edgeSize = 16,
        insets   = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.10, 0.95)
    frame:SetBackdropBorderColor(0.4, 0.4, 0.5, 0.9)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", PADDING, -8)
    frame.title:SetText("|cffFFD640MFR|r")

    frame.subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.subtitle:SetPoint("LEFT", frame.title, "RIGHT", 6, 0)

    frame.closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.closeBtn:SetPoint("TOPRIGHT", 0, 0)
    frame.closeBtn:SetSize(24, 24)

    -- ScrollFrame for the player rows
    local scrollFrame = CreateFrame("ScrollFrame", "MFRRatingDialogScroll", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", PADDING, -HEADER_HEIGHT)
    scrollFrame:SetPoint("BOTTOMRIGHT", -PADDING - 16, PADDING)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(DIALOG_WIDTH - (PADDING * 2) - 16)
    content:SetHeight(1)  -- dynamic
    scrollFrame:SetScrollChild(content)

    frame.scrollFrame = scrollFrame
    frame.content = content

    frame.playerRows = {}
    frame:Hide()
    return frame
end

----------------------------------------------------------------------
-- Create one compact player row
----------------------------------------------------------------------

local function CreatePlayerRow(parent)
    local rowWidth = DIALOG_WIDTH - (PADDING * 2) - 16
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(rowWidth, ROW_HEIGHT)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(0, 0, 0, 0)

    row.roleIcon = row:CreateTexture(nil, "ARTWORK")
    row.roleIcon:SetSize(16, 16)
    row.roleIcon:SetPoint("LEFT", 2, 0)

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.nameText:SetPoint("LEFT", 22, 0)
    row.nameText:SetWidth(130)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    -- Star widget — env is set at show time via row.env
    row.starWidget = MFR:CreateStarWidget(row, 16, 1, true, function(rating)
        if row.playerKey and row.env then
            MFR:GetOrCreateEnvData(row.playerInfo.name, row.playerInfo.realm,
                row.playerInfo.class, row.env, row.playerInfo.role)
            MFR:SetRating(row.playerKey, row.env, rating)
            MFR:RefreshMainFrame()
        end
    end)
    row.starWidget:SetPoint("LEFT", 156, 0)

    -- Favorite button
    row.favBtn = CreateFrame("Button", nil, row)
    row.favBtn:SetSize(20, 20)
    row.favBtn:SetPoint("LEFT", 250, 0)
    row.favBtn.tex = row.favBtn:CreateTexture(nil, "ARTWORK")
    row.favBtn.tex:SetAllPoints()
    MFR:SetStatusButtonDimmed(row.favBtn.tex, true)

    row.favBtn:SetScript("OnClick", function(self)
        if not row.playerKey or not row.env then return end
        MFR:GetOrCreateEnvData(row.playerInfo.name, row.playerInfo.realm,
            row.playerInfo.class, row.env, row.playerInfo.role)
        local newStatus = MFR:ToggleFavorite(row.playerKey, row.env)
        if newStatus == MFR.STATUS.FAVORITE then
            MFR:SetStatusIcon(self.tex, MFR.STATUS.FAVORITE)
            MFR:SetStatusButtonDimmed(row.blBtn.tex, false)
        else
            MFR:SetStatusButtonDimmed(self.tex, true)
        end
        MFR:RefreshMainFrame()
    end)
    row.favBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Favorite", 0.2, 0.9, 0.2)
        GameTooltip:Show()
    end)
    row.favBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Blacklist button
    row.blBtn = CreateFrame("Button", nil, row)
    row.blBtn:SetSize(20, 20)
    row.blBtn:SetPoint("LEFT", 276, 0)
    row.blBtn.tex = row.blBtn:CreateTexture(nil, "ARTWORK")
    row.blBtn.tex:SetAllPoints()
    MFR:SetStatusButtonDimmed(row.blBtn.tex, false)

    row.blBtn:SetScript("OnClick", function(self)
        if not row.playerKey or not row.env then return end
        MFR:GetOrCreateEnvData(row.playerInfo.name, row.playerInfo.realm,
            row.playerInfo.class, row.env, row.playerInfo.role)
        local newStatus = MFR:ToggleBlacklist(row.playerKey, row.env)
        if newStatus == MFR.STATUS.BLACKLIST then
            MFR:SetStatusIcon(self.tex, MFR.STATUS.BLACKLIST)
            MFR:SetStatusButtonDimmed(row.favBtn.tex, true)
        else
            MFR:SetStatusButtonDimmed(self.tex, false)
        end
        MFR:RefreshMainFrame()
    end)
    row.blBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Blacklist", 0.9, 0.2, 0.2)
        GameTooltip:Show()
    end)
    row.blBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.playerKey = nil
    row.playerInfo = nil
    row.env = nil

    return row
end

----------------------------------------------------------------------
-- Show the compact rating popup
----------------------------------------------------------------------

function MFR:ShowRatingDialog(playersInfo, dungeonInfo, env)
    if not self.ratingDialog then
        self.ratingDialog = CreateRatingDialog()
    end

    env = env or self:GetCurrentEnv() or MFR.ENV.MYTHICPLUS

    local dialog = self.ratingDialog
    local myName = UnitName("player")
    local myRealm = GetNormalizedRealmName()

    -- Subtitle
    if dungeonInfo and dungeonInfo.keyLevel and dungeonInfo.keyLevel > 0 then
        -- M+ completion: show key level, timed/depleted, completion time
        local timedStr = dungeonInfo.timed and "|cff00ff00Timed|r" or "|cffff4444Depleted|r"
        dialog.subtitle:SetText(string.format("%s %s +%d  %s  %s",
            self:GetEnvLabel(env),
            dungeonInfo.dungeonName or "??",
            dungeonInfo.keyLevel,
            timedStr,
            MFR:FormatDuration(dungeonInfo.completionTime)
        ))
    elseif dungeonInfo and dungeonInfo.dungeonName then
        -- Non-M+: show dungeon name and difficulty
        local diffStr = dungeonInfo.difficultyName or ""
        if diffStr ~= "" then diffStr = " |cffaaaaaa(" .. diffStr .. ")|r" end
        dialog.subtitle:SetText(string.format("%s %s%s",
            self:GetEnvLabel(env),
            dungeonInfo.dungeonName,
            diffStr
        ))
    else
        dialog.subtitle:SetText(self:GetEnvLabel(env))
    end

    for _, row in ipairs(dialog.playerRows) do row:Hide() end

    -- Filter out self, then sort: Tank → Healer → DPS, alphabetical within each role
    local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }
    local filteredPlayers = {}
    for _, info in ipairs(playersInfo) do
        if info.name ~= myName or info.realm ~= myRealm then
            table.insert(filteredPlayers, info)
        end
    end
    table.sort(filteredPlayers, function(a, b)
        local roleA = ROLE_ORDER[a.role] or 4
        local roleB = ROLE_ORDER[b.role] or 4
        if roleA ~= roleB then return roleA < roleB end
        return (a.name or ""):lower() < (b.name or ""):lower()
    end)

    local rowIndex = 0
    for _, info in ipairs(filteredPlayers) do
        rowIndex = rowIndex + 1

            if not dialog.playerRows[rowIndex] then
                dialog.playerRows[rowIndex] = CreatePlayerRow(dialog.content)
            end

            local row = dialog.playerRows[rowIndex]
            local key = MFR:PlayerKey(info.name, info.realm)
            row.playerKey = key
            row.playerInfo = info
            row.env = env

            if rowIndex % 2 == 0 then
                row.bg:SetColorTexture(0.15, 0.15, 0.22, 0.4)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end

            -- Role icon
            if MFR.ROLE_TEXCOORDS[info.role] then
                MFR:SetRoleIcon(row.roleIcon, info.role)
            else
                row.roleIcon:Hide()
            end

            row.nameText:SetText(MFR:ClassColorText(info.name or "??", info.class or "UNKNOWN"))

            -- Pre-fill from existing env data
            local envData = MFR:GetEnvData(key, env)
            if envData then
                row.starWidget:SetRating(envData.rating or 0)
                if envData.status == MFR.STATUS.FAVORITE then
                    MFR:SetStatusIcon(row.favBtn.tex, MFR.STATUS.FAVORITE)
                else
                    MFR:SetStatusButtonDimmed(row.favBtn.tex, true)
                end
                if envData.status == MFR.STATUS.BLACKLIST then
                    MFR:SetStatusIcon(row.blBtn.tex, MFR.STATUS.BLACKLIST)
                else
                    MFR:SetStatusButtonDimmed(row.blBtn.tex, false)
                end
            else
                row.starWidget:SetRating(0)
                MFR:SetStatusButtonDimmed(row.favBtn.tex, true)
                MFR:SetStatusButtonDimmed(row.blBtn.tex, false)
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", dialog.content, "TOPLEFT", 0,
                -((rowIndex - 1) * (ROW_HEIGHT + ROW_SPACING)))
            row:Show()
    end

    -- Size the content frame to fit all rows
    local contentHeight = rowIndex * (ROW_HEIGHT + ROW_SPACING)
    dialog.content:SetHeight(math.max(contentHeight, 1))

    -- Cap the dialog height so it doesn't overflow the screen
    local maxContentHeight = MAX_VISIBLE_ROWS * (ROW_HEIGHT + ROW_SPACING)
    local visibleContentHeight = math.min(contentHeight, maxContentHeight)
    local dialogHeight = visibleContentHeight + HEADER_HEIGHT + PADDING

    dialog:SetHeight(dialogHeight)

    -- Show/hide the scrollbar based on whether we need it
    local scrollBar = dialog.scrollFrame.ScrollBar or _G["MFRRatingDialogScrollScrollBar"]
    if scrollBar then
        if contentHeight > maxContentHeight then
            scrollBar:Show()
        else
            scrollBar:Hide()
        end
    end

    dialog:Show()

    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainFrame()
    end
end

----------------------------------------------------------------------
-- Single-player rating (right-click menu)
----------------------------------------------------------------------

function MFR:ShowSingleRatingDialog(name, realm, classToken, role, env)
    env = env or self:GetCurrentEnv()

    local playersInfo = {
        {
            name  = UnitName("player"),
            realm = GetNormalizedRealmName(),
            class = select(2, UnitClass("player")),
            role  = "DAMAGER",
        },
        {
            name  = name,
            realm = realm or GetNormalizedRealmName(),
            class = classToken or "UNKNOWN",
            role  = role,
            score = MFR:GetRaiderIOScore(name, realm),
        },
    }

    self:ShowRatingDialog(playersInfo, nil, env)
end
