----------------------------------------------------------------------
-- MFR - MainFrame.lua
-- Main player list browser with search, filters, sorting, detail view
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local FRAME_WIDTH = 800
local FRAME_HEIGHT = 520
local ROW_HEIGHT = 28
local HEADER_HEIGHT = 24
local VISIBLE_ROWS = 13
local PADDING = 10

-- Current filter/sort state
local currentFilters = {
    search      = "",
    status      = "all",
    role        = "all",
    env         = "all",
    minKeyLevel = 0,
    sortField   = "rating",
    descending  = true,
}

local filteredEntries = {}  -- list of { key, env, player, envData }

----------------------------------------------------------------------
-- Reusable dropdown filter widget
-- Creates a button that opens a popup menu of options
----------------------------------------------------------------------

local activeDropdownMenu = nil -- track open menu to close on outside click

function MFR:CreateFilterDropdown(parent, width, options, onSelect)
    -- The trigger button styled like a native WoW dropdown
    local btn = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 22)
    btn:EnableMouse(true)
    btn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true, tileSize = 16, edgeSize = 12,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    btn:SetBackdropColor(0.07, 0.07, 0.10, 0.9)
    btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)

    -- Selected text label
    btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.label:SetPoint("LEFT", 8, 0)
    btn.label:SetPoint("RIGHT", -18, 0)
    btn.label:SetJustifyH("LEFT")
    btn.label:SetText(options[1].label)

    -- Arrow button on the right (native WoW dropdown arrow)
    local arrowBtn = CreateFrame("Button", nil, btn)
    arrowBtn:SetSize(18, 22)
    arrowBtn:SetPoint("RIGHT", 0, 0)

    local arrowTex = arrowBtn:CreateTexture(nil, "ARTWORK")
    arrowTex:SetSize(18, 18)
    arrowTex:SetPoint("CENTER", 0, 0)
    arrowTex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")

    local arrowHighlight = arrowBtn:CreateTexture(nil, "HIGHLIGHT")
    arrowHighlight:SetSize(18, 18)
    arrowHighlight:SetPoint("CENTER", 0, 0)
    arrowHighlight:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Over")

    btn.selectedValue = options[1].value

    -- Hover effect on the whole button
    btn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(0.5, 0.5, 0.6, 1.0)
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
    end)

    -----------------------------------------------
    -- The dropdown popup menu (WoW native style)
    -----------------------------------------------
    local menu = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(100)
    menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -1)
    menu:SetWidth(width)
    menu:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true, tileSize = 16, edgeSize = 12,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    menu:SetBackdropColor(0.09, 0.09, 0.12, 0.97)
    menu:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.9)
    menu:Hide()

    -- Build option rows
    local OPTION_HEIGHT = 22
    local OPTION_PAD = 4
    menu:SetHeight((#options * OPTION_HEIGHT) + (OPTION_PAD * 2))

    menu.optButtons = {}
    for i, opt in ipairs(options) do
        local optBtn = CreateFrame("Button", nil, menu)
        optBtn:SetSize(width - (OPTION_PAD * 2), OPTION_HEIGHT)
        optBtn:SetPoint("TOPLEFT", OPTION_PAD, -OPTION_PAD - ((i - 1) * OPTION_HEIGHT))

        -- Hover highlight bar
        local highlight = optBtn:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.25, 0.50, 0.80, 0.3)

        -- Selected check indicator
        local check = optBtn:CreateTexture(nil, "ARTWORK")
        check:SetSize(12, 12)
        check:SetPoint("LEFT", 4, 0)
        local atlasOk = pcall(function() check:SetAtlas("common-icon-checkmark") end)
        if not atlasOk then
            check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            check:SetSize(14, 14)
        end
        check:SetVertexColor(0.9, 0.8, 0.0)
        check:Hide()
        optBtn.check = check

        -- Option text
        local text = optBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", 20, 0)
        text:SetText(opt.label)
        optBtn.text = text

        optBtn:SetScript("OnClick", function()
            btn.selectedValue = opt.value
            btn.label:SetText(opt.label)
            -- Update check marks
            for _, ob in ipairs(menu.optButtons) do
                ob.check:Hide()
            end
            check:Show()
            menu:Hide()
            activeDropdownMenu = nil
            if onSelect then
                onSelect(opt.value)
            end
        end)

        menu.optButtons[i] = optBtn

        -- Show check on initial selection
        if i == 1 then check:Show() end
    end

    -- Toggle menu on click (both the frame body and the arrow)
    local function ToggleMenu()
        if menu:IsShown() then
            menu:Hide()
            activeDropdownMenu = nil
        else
            if activeDropdownMenu and activeDropdownMenu ~= menu then
                activeDropdownMenu:Hide()
            end
            menu:Show()
            activeDropdownMenu = menu
        end
    end

    btn:SetScript("OnMouseDown", ToggleMenu)
    arrowBtn:SetScript("OnClick", ToggleMenu)

    -- Close dropdown when clicking elsewhere
    if not MFR._dropdownCloseHooked then
        MFR._dropdownCloseHooked = true
        local closer = CreateFrame("Frame")
        closer:SetScript("OnUpdate", function()
            if activeDropdownMenu and activeDropdownMenu:IsShown() then
                if not activeDropdownMenu:IsMouseOver()
                   and not activeDropdownMenu:GetParent():IsMouseOver() then
                    if IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton") then
                        activeDropdownMenu:Hide()
                        activeDropdownMenu = nil
                    end
                end
            end
        end)
    end

    return btn
end

----------------------------------------------------------------------
-- Create the main frame (lazy initialized)
----------------------------------------------------------------------

local function CreateMainFrame()
    local frame = CreateFrame("Frame", "MFRMainFrame", UIParent, "BackdropTemplate")
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)

    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.10, 0.97)

    -- Title
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", 16, -16)
    frame.title:SetText("|cffFFD640MythicFriendRater|r")

    -- Player count
    frame.countText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.countText:SetPoint("LEFT", frame.title, "RIGHT", 12, 0)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- ESC to close
    tinsert(UISpecialFrames, "MFRMainFrame")

    ------------------------------------------------
    -- Filter bar
    ------------------------------------------------
    local filterBar = CreateFrame("Frame", nil, frame)
    filterBar:SetPoint("TOPLEFT", 14, -40)
    filterBar:SetPoint("TOPRIGHT", -14, -40)
    filterBar:SetHeight(30)

    -- Search box
    local searchBox = CreateFrame("EditBox", "MFRSearchBox", filterBar, "SearchBoxTemplate")
    searchBox:SetSize(150, 22)
    searchBox:SetPoint("LEFT", 0, 0)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        currentFilters.search = self:GetText()
        MFR:RefreshMainFrame()
    end)
    frame.searchBox = searchBox

    -- Status dropdown
    local statusLabel = filterBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusLabel:SetPoint("LEFT", searchBox, "RIGHT", 10, 0)
    statusLabel:SetText("Status:")

    local statusDropdown = MFR:CreateFilterDropdown(filterBar, 95, {
        { value = "all",       label = "All",                  plain = "All" },
        { value = "favorite",  label = "|cff33ee33Favorites|r", plain = "Favorites" },
        { value = "blacklist", label = "|cffee3333Blacklist|r",  plain = "Blacklist" },
        { value = "neutral",   label = "Neutral",              plain = "Neutral" },
    }, function(value)
        currentFilters.status = value
        MFR:RefreshMainFrame()
    end)
    statusDropdown:SetPoint("LEFT", statusLabel, "RIGHT", 4, 0)

    -- Role dropdown
    local roleLabel = filterBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    roleLabel:SetPoint("LEFT", statusDropdown, "RIGHT", 10, 0)
    roleLabel:SetText("Role:")

    local roleDropdown = MFR:CreateFilterDropdown(filterBar, 85, {
        { value = "all",     label = "All Roles", plain = "All Roles" },
        { value = "TANK",    label = "Tank",      plain = "Tank" },
        { value = "HEALER",  label = "Healer",    plain = "Healer" },
        { value = "DAMAGER", label = "DPS",        plain = "DPS" },
    }, function(value)
        currentFilters.role = value
        MFR:RefreshMainFrame()
    end)
    roleDropdown:SetPoint("LEFT", roleLabel, "RIGHT", 4, 0)

    -- Min key level filter
    local keyLabel = filterBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    keyLabel:SetPoint("LEFT", roleDropdown, "RIGHT", 10, 0)
    keyLabel:SetText("Key:")

    local keyInput = CreateFrame("EditBox", "MFRMinKeyInput", filterBar, "InputBoxTemplate")
    keyInput:SetSize(35, 22)
    keyInput:SetPoint("LEFT", keyLabel, "RIGHT", 6, 0)
    keyInput:SetAutoFocus(false)
    keyInput:SetNumeric(true)
    keyInput:SetMaxLetters(3)
    keyInput:SetFontObject(GameFontHighlightSmall)
    keyInput:SetScript("OnEnterPressed", function(self)
        currentFilters.minKeyLevel = tonumber(self:GetText()) or 0
        MFR:RefreshMainFrame()
        self:ClearFocus()
    end)
    keyInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    keyInput:SetScript("OnTextChanged", function(self)
        -- Live filter as you type
        currentFilters.minKeyLevel = tonumber(self:GetText()) or 0
        MFR:RefreshMainFrame()
    end)

    -- Environment dropdown
    local envLabel = filterBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    envLabel:SetPoint("LEFT", keyInput, "RIGHT", 10, 0)
    envLabel:SetText("Env:")

    local envOptions = {{ value = "all", label = "All Envs", plain = "All" }}
    for _, envKey in ipairs(MFR.ENV_LIST) do
        local info = MFR.ENV_DISPLAY[envKey]
        table.insert(envOptions, { value = envKey, label = info.label, plain = info.label })
    end

    local envDropdown = MFR:CreateFilterDropdown(filterBar, 85, envOptions, function(value)
        currentFilters.env = value
        MFR:RefreshMainFrame()
    end)
    envDropdown:SetPoint("LEFT", envLabel, "RIGHT", 4, 0)

    ------------------------------------------------
    -- Column headers
    ------------------------------------------------
    local headerY = -76

    local columns = {
        { field = "role",       label = "",         width = 22,  x = 14 },
        { field = "name",       label = "Player",   width = 155, x = 36 },
        { field = "env",        label = "Env",      width = 60,  x = 191 },
        { field = "rating",     label = "Rating",   width = 95,  x = 251 },
        { field = "status",     label = "Status",   width = 80,  x = 346 },
        { field = "highestKey", label = "Best Key",  width = 65,  x = 426 },
        { field = "lastRun",    label = "Last Run",  width = 70,  x = 491 },
        { field = nil,          label = "Notes",     width = 145, x = 561 },
        { field = "timesRun",   label = "Runs",      width = 48,  x = 706 },
    }

    frame.headers = {}
    for _, col in ipairs(columns) do
        local header = CreateFrame("Button", nil, frame)
        header:SetHeight(HEADER_HEIGHT)
        header:SetPoint("TOPLEFT", col.x, headerY)
        header:SetWidth(col.width)

        local text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        text:SetPoint("LEFT")
        text:SetText(col.label)
        header.text = text

        local arrow = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        arrow:SetPoint("LEFT", text, "RIGHT", 4, 0)
        arrow:SetText("")
        header.arrow = arrow

        if col.field then
            header:SetScript("OnClick", function()
                if currentFilters.sortField == col.field then
                    currentFilters.descending = not currentFilters.descending
                else
                    currentFilters.sortField = col.field
                    currentFilters.descending = true
                end
                MFR:UpdateHeaderArrows(frame)
                MFR:RefreshMainFrame()
            end)
            header:SetScript("OnEnter", function(self)
                self.text:SetTextColor(1, 1, 1)
            end)
            header:SetScript("OnLeave", function(self)
                self.text:SetTextColor(0.8, 0.8, 0.0)
            end)
        end

        header.field = col.field
        table.insert(frame.headers, header)
    end

    -- Header underline
    local headerLine = frame:CreateTexture(nil, "ARTWORK")
    headerLine:SetColorTexture(0.4, 0.4, 0.5, 0.6)
    headerLine:SetHeight(1)
    headerLine:SetPoint("TOPLEFT", 14, headerY - HEADER_HEIGHT)
    headerLine:SetPoint("TOPRIGHT", -14, headerY - HEADER_HEIGHT)

    ------------------------------------------------
    -- Scrollable list area
    ------------------------------------------------
    local listTop = headerY - HEADER_HEIGHT - 4

    -- Scroll frame
    local scrollFrame = CreateFrame("ScrollFrame", "MFRScrollFrame", frame, "FauxScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 14, listTop)
    scrollFrame:SetPoint("BOTTOMRIGHT", -32, 52)

    frame.scrollFrame = scrollFrame
    frame.rows = {}

    -- Create row buttons
    for i = 1, VISIBLE_ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 14, listTop - ((i - 1) * ROW_HEIGHT))
        row:SetPoint("RIGHT", -32, 0)

        -- Alternating background
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        if i % 2 == 0 then
            row.bg:SetColorTexture(0.12, 0.12, 0.18, 0.5)
        else
            row.bg:SetColorTexture(0.08, 0.08, 0.12, 0.3)
        end

        -- Highlight
        row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
        row.highlight:SetAllPoints()
        row.highlight:SetColorTexture(1.0, 0.84, 0.25, 0.15)

        -- Role icon column
        row.roleIcon = row:CreateTexture(nil, "ARTWORK")
        row.roleIcon:SetSize(16, 16)
        row.roleIcon:SetPoint("LEFT", 4, 0)

        -- Name column
        row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.nameText:SetPoint("LEFT", 22, 0)
        row.nameText:SetWidth(155)
        row.nameText:SetJustifyH("LEFT")

        -- Env column
        row.envText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.envText:SetPoint("LEFT", 177, 0)
        row.envText:SetWidth(60)
        row.envText:SetJustifyH("LEFT")

        -- Rating column
        row.ratingText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        row.ratingText:SetPoint("LEFT", 237, 0)
        row.ratingText:SetWidth(95)
        row.ratingText:SetJustifyH("LEFT")

        -- Status column
        row.statusIcon = row:CreateTexture(nil, "ARTWORK")
        row.statusIcon:SetSize(16, 16)
        row.statusIcon:SetPoint("LEFT", 332, 0)

        row.statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.statusText:SetPoint("LEFT", 350, 0)
        row.statusText:SetWidth(60)
        row.statusText:SetJustifyH("LEFT")

        -- Highest key column
        row.keyText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.keyText:SetPoint("LEFT", 412, 0)
        row.keyText:SetWidth(65)
        row.keyText:SetJustifyH("CENTER")

        -- Last run column
        row.lastRunText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.lastRunText:SetPoint("LEFT", 477, 0)
        row.lastRunText:SetWidth(70)
        row.lastRunText:SetJustifyH("LEFT")

        -- Notes
        row.notesText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.notesText:SetPoint("LEFT", 547, 0)
        row.notesText:SetWidth(145)
        row.notesText:SetJustifyH("LEFT")
        row.notesText:SetWordWrap(false)

        -- Times run column (rightmost)
        row.runsText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.runsText:SetPoint("LEFT", 692, 0)
        row.runsText:SetWidth(48)
        row.runsText:SetJustifyH("CENTER")

        -- Click handlers
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if not self.playerKey or not self.entryEnv then return end
            if button == "LeftButton" then
                MFR:ShowPlayerDetail(self.playerKey, self.entryEnv)
            elseif button == "RightButton" then
                MFR:ShowRowContextMenu(self, self.playerKey, self.entryEnv)
            end
        end)

        -- Tooltip on hover
        row:SetScript("OnEnter", function(self)
            if self.playerKey and self.entryEnv then
                MFR:ShowPlayerTooltip(self, self.playerKey, self.entryEnv)
            end
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        row.playerKey = nil
        row.entryEnv = nil
        frame.rows[i] = row
    end

    -- Scroll handler
    scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, function()
            MFR:UpdateMainFrameRows()
        end)
    end)

    ------------------------------------------------
    -- Bottom bar (export/import buttons)
    ------------------------------------------------
    local exportBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    exportBtn:SetSize(100, 24)
    exportBtn:SetPoint("BOTTOMLEFT", 14, 14)
    exportBtn:SetText("Export")
    exportBtn:SetScript("OnClick", function() MFR:ShowExportFrame() end)

    local importBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    importBtn:SetSize(100, 24)
    importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)
    importBtn:SetText("Import")
    importBtn:SetScript("OnClick", function() MFR:ShowImportFrame() end)

    local recentBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    recentBtn:SetSize(100, 24)
    recentBtn:SetPoint("LEFT", importBtn, "RIGHT", 8, 0)
    recentBtn:SetText("Recent")
    recentBtn:SetScript("OnClick", function() MFR:ShowRecentPanel() end)

    local addPlayerBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addPlayerBtn:SetSize(100, 24)
    addPlayerBtn:SetPoint("LEFT", recentBtn, "RIGHT", 8, 0)
    addPlayerBtn:SetText("Add Player")
    addPlayerBtn:SetScript("OnClick", function() MFR:ShowAddPlayerForm() end)

    local groupCheckBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    groupCheckBtn:SetSize(100, 24)
    groupCheckBtn:SetPoint("LEFT", addPlayerBtn, "RIGHT", 8, 0)
    groupCheckBtn:SetText("Group Check")
    groupCheckBtn:SetScript("OnClick", function() MFR:ShowGroupCheck() end)

    -- RIO status indicator
    local rioText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rioText:SetPoint("BOTTOMRIGHT", -14, 18)
    if MFR:HasRaiderIO() then
        rioText:SetText("|cff00ff00RaiderIO detected|r")
    else
        rioText:SetText("|cff888888RaiderIO not detected|r")
    end
    frame.rioText = rioText

    frame:Hide()
    return frame
end

----------------------------------------------------------------------
-- Update header sort arrows
----------------------------------------------------------------------

function MFR:UpdateHeaderArrows(frame)
    for _, header in ipairs(frame.headers) do
        if header.field == currentFilters.sortField then
            header.arrow:SetText(currentFilters.descending and " v" or " ^")
            header.text:SetTextColor(1, 0.82, 0)
        else
            header.arrow:SetText("")
            header.text:SetTextColor(0.8, 0.8, 0.0)
        end
    end
end

----------------------------------------------------------------------
-- Update visible rows from filtered data
----------------------------------------------------------------------

function MFR:UpdateMainFrameRows()
    local frame = self.mainFrame
    if not frame then return end

    local offset = FauxScrollFrame_GetOffset(frame.scrollFrame)

    for i = 1, VISIBLE_ROWS do
        local row = frame.rows[i]
        local dataIdx = offset + i

        if dataIdx <= #filteredEntries then
            local entry = filteredEntries[dataIdx]
            local player = entry.player
            local envData = entry.envData
            local env = entry.env

            row.playerKey = entry.key
            row.entryEnv = env

            -- Role icon
            local displayRole = nil
            if envData.roles then
                if envData.roles["TANK"] then displayRole = "TANK"
                elseif envData.roles["HEALER"] then displayRole = "HEALER"
                elseif envData.roles["DAMAGER"] then displayRole = "DAMAGER"
                end
            end
            if displayRole and MFR.ROLE_TEXCOORDS[displayRole] then
                MFR:SetRoleIcon(row.roleIcon, displayRole)
            else
                row.roleIcon:Hide()
            end

            -- Name
            row.nameText:SetText(self:ClassColorText(player.name or "??", player.class or "UNKNOWN"))

            -- Env tag
            row.envText:SetText(self:GetEnvLabel(env))

            -- Rating
            if envData.rating then
                row.ratingText:SetText(self:GetStarString(envData.rating))
            else
                row.ratingText:SetText("|cff666666Unrated|r")
            end

            -- Status
            local statusInfo = MFR.STATUS_DISPLAY[envData.status] or MFR.STATUS_DISPLAY[MFR.STATUS.NEUTRAL]
            MFR:SetStatusIcon(row.statusIcon, envData.status)
            row.statusText:SetText(self:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b))

            -- Highest key
            if envData.highestKeyTogether and envData.highestKeyTogether > 0 then
                row.keyText:SetText("|cffFFD640+" .. envData.highestKeyTogether .. "|r")
            else
                row.keyText:SetText("-")
            end

            -- Times run
            row.runsText:SetText(tostring(envData.timesRun or 0))

            -- Last run date
            row.lastRunText:SetText(self:FormatTimestamp(envData.lastRunDate and envData.lastRunDate > 0 and envData.lastRunDate or nil))

            -- Notes
            local notes = envData.notes or ""
            if #notes > 20 then notes = notes:sub(1, 20) .. "..." end
            row.notesText:SetText(notes)

            -- Row tinting
            if envData.status == MFR.STATUS.BLACKLIST then
                row.bg:SetColorTexture(0.25, 0.05, 0.05, 0.5)
            elseif envData.status == MFR.STATUS.FAVORITE then
                row.bg:SetColorTexture(0.05, 0.18, 0.05, 0.5)
            elseif i % 2 == 0 then
                row.bg:SetColorTexture(0.12, 0.12, 0.18, 0.5)
            else
                row.bg:SetColorTexture(0.08, 0.08, 0.12, 0.3)
            end

            row:Show()
        else
            row.playerKey = nil
            row.entryEnv = nil
            row:Hide()
        end
    end

    FauxScrollFrame_Update(frame.scrollFrame, #filteredEntries, VISIBLE_ROWS, ROW_HEIGHT)
end

----------------------------------------------------------------------
-- Refresh the entire list (re-filter and re-sort)
----------------------------------------------------------------------

function MFR:RefreshMainFrame()
    if not self.mainFrame or not self.mainFrame:IsShown() then return end

    filteredEntries = self:FilterPlayers(currentFilters)

    self.mainFrame.countText:SetText(string.format("(%d entries / %d players)", #filteredEntries, self:GetPlayerCount()))
    self:UpdateHeaderArrows(self.mainFrame)
    self:UpdateMainFrameRows()
end

----------------------------------------------------------------------
-- Toggle main frame visibility
----------------------------------------------------------------------

function MFR:ToggleMainFrame()
    if not self.mainFrame then
        self.mainFrame = CreateMainFrame()
    end

    if self.mainFrame:IsShown() then
        self.mainFrame:Hide()
    else
        self.mainFrame:Show()
        self:RefreshMainFrame()
    end
end

----------------------------------------------------------------------
-- Player tooltip (on row hover)
----------------------------------------------------------------------

function MFR:ShowPlayerTooltip(anchor, playerKey, env)
    local player = self:GetPlayerByKey(playerKey)
    if not player then return end
    local envData = self:GetEnvData(playerKey, env)

    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:SetText(self:ClassColorText(player.name .. "-" .. player.realm, player.class))

    -- Env tag
    GameTooltip:AddLine(self:GetEnvLabel(env), 0.8, 0.8, 0.8)

    if envData then
        -- Status
        local statusInfo = MFR.STATUS_DISPLAY[envData.status]
        if envData.status ~= MFR.STATUS.NEUTRAL and statusInfo then
            GameTooltip:AddLine(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b)
        end

        -- Rating
        if envData.rating then
            local r, g, b = self:GetRatingColor(envData.rating)
            GameTooltip:AddLine("Rating: " .. self:GetStarString(envData.rating), r, g, b)
        else
            GameTooltip:AddLine("Rating: Unrated", 0.5, 0.5, 0.5)
        end

        -- Roles
        if envData.roles then
            local roleStr = ""
            for role, _ in pairs(envData.roles) do
                if roleStr ~= "" then roleStr = roleStr .. ", " end
                roleStr = roleStr .. (role == "DAMAGER" and "DPS" or role:sub(1,1) .. role:sub(2):lower())
            end
            if roleStr ~= "" then
                GameTooltip:AddLine("Roles seen: " .. roleStr, 0.7, 0.7, 0.7)
            end
        end

        -- Stats
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Runs together:", tostring(envData.timesRun or 0), 0.8, 0.8, 0.8, 1, 1, 1)
        if envData.highestKeyTogether and envData.highestKeyTogether > 0 then
            GameTooltip:AddDoubleLine("Highest key:", "+" .. envData.highestKeyTogether, 0.8, 0.8, 0.8, 1.0, 0.84, 0.25)
        end
        if envData.lastRunDate and envData.lastRunDate > 0 then
            GameTooltip:AddDoubleLine("Last run:", self:FormatTimestamp(envData.lastRunDate), 0.8, 0.8, 0.8, 1, 1, 1)
        end

        -- RIO
        local rioScore = envData.lastRIOScore
        if rioScore then
            local r, g, b = self:GetRaiderIOScoreColor(rioScore)
            GameTooltip:AddDoubleLine("Last known RIO:", tostring(rioScore), 0.8, 0.8, 0.8, r, g, b)
        end

        -- Notes
        if envData.notes and envData.notes ~= "" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Notes: " .. envData.notes, 0.9, 0.9, 0.7, true)
        end
    end

    -- Show other environments this player appears in
    if player.environments then
        local otherEnvs = {}
        for e, _ in pairs(player.environments) do
            if e ~= env then
                table.insert(otherEnvs, self:GetEnvLabel(e))
            end
        end
        if #otherEnvs > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Also tracked in: " .. table.concat(otherEnvs, ", "), 0.6, 0.6, 0.6)
        end
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cff888888Left-click: view details  |  Right-click: actions|r")
    GameTooltip:Show()
end

----------------------------------------------------------------------
-- Row right-click context menu
----------------------------------------------------------------------

function MFR:ShowRowContextMenu(anchor, playerKey, env)
    local player = self:GetPlayerByKey(playerKey)
    if not player then return end
    local envData = self:GetEnvData(playerKey, env)

    -- Use the native WoW menu system (MenuUtil, 11.0+)
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        -- Fallback for unexpected API absence
        self:ShowPlayerDetail(playerKey, env)
        return
    end

    MenuUtil.CreateContextMenu(anchor, function(ownerRegion, rootDescription)
        local name, realm = self:SplitPlayerKey(playerKey)
        local displayName = self:ClassColorText(name, player.class) .. "  " .. self:GetEnvLabel(env)

        rootDescription:CreateTitle(displayName)

        -- Whisper
        rootDescription:CreateButton("Whisper", function()
            ChatFrame_OpenChat("/w " .. name .. "-" .. realm .. " ")
        end)

        -- Invite
        rootDescription:CreateButton("Invite", function()
            InviteUnit(name .. "-" .. realm)
        end)

        rootDescription:CreateDivider()

        -- Favorite toggle
        if envData then
            local isFav = envData.status == MFR.STATUS.FAVORITE
            rootDescription:CreateButton(isFav and "|cff33ee33Remove Favorite|r" or "|cff33ee33Favorite|r", function()
                self:ToggleFavorite(playerKey, env)
                self:RefreshMainFrame()
            end)

            -- Blacklist toggle
            local isBL = envData.status == MFR.STATUS.BLACKLIST
            rootDescription:CreateButton(isBL and "|cffee3333Remove Blacklist|r" or "|cffee3333Blacklist|r", function()
                self:ToggleBlacklist(playerKey, env)
                self:RefreshMainFrame()
            end)
        end

        rootDescription:CreateDivider()

        -- View detail
        rootDescription:CreateButton("View Details", function()
            self:ShowPlayerDetail(playerKey, env)
        end)

        -- Remove
        rootDescription:CreateButton("|cffff4444Remove|r", function()
            StaticPopupDialogs["MFR_DELETE_CONFIRM"] = {
                text = "Remove " .. name .. "'s " .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. " data?",
                button1 = "Yes",
                button2 = "No",
                OnAccept = function()
                    self:DeletePlayerEnv(playerKey, env)
                    self:RefreshMainFrame()
                    self:Print("Player environment data removed.")
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
            }
            StaticPopup_Show("MFR_DELETE_CONFIRM")
        end)
    end)
end

----------------------------------------------------------------------
-- Player detail panel (run history popup)
----------------------------------------------------------------------

function MFR:ShowPlayerDetail(playerKey, env)
    local player = self:GetPlayerByKey(playerKey)
    if not player then return end
    env = env or MFR.ENV.MYTHICPLUS
    local envData = self:GetEnvData(playerKey, env)
    if not envData then return end

    if not self.detailFrame then
        self.detailFrame = self:CreateDetailFrame()
    end

    local df = self.detailFrame
    df.playerKey = playerKey
    df.env = env

    -- Title
    df.title:SetText(self:ClassColorText(player.name .. "-" .. player.realm, player.class) .. "  " .. self:GetEnvLabel(env))

    -- Status/Runs info (rating is shown via the star widget)
    local statusInfo = MFR.STATUS_DISPLAY[envData.status]
    df.infoText:SetText(string.format("%s  |  Runs: %d",
        self:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b),
        envData.timesRun or 0
    ))

    -- Notes
    df.notesBox:SetText(envData.notes or "")

    -- Run history
    local runs = envData.runs or {}
    local historyText = ""
    local sortedRuns = {}
    for _, run in ipairs(runs) do table.insert(sortedRuns, run) end
    table.sort(sortedRuns, function(a, b) return (a.date or 0) > (b.date or 0) end)

    for _, run in ipairs(sortedRuns) do
        local line
        if run.keyLevel and run.keyLevel > 0 then
            -- M+ run: show key level, timed/depleted, time, deaths
            local timedStr = run.timed and "|cff00ff00Timed|r" or "|cffff4444Depleted|r"
            local deathStr = (run.deaths and run.deaths > 0) and string.format(" (%d deaths)", run.deaths) or ""
            line = string.format("|cffFFD640+%d|r %s  -  %s  %s  -  %s%s",
                run.keyLevel,
                run.dungeonName or "Unknown",
                timedStr,
                MFR:FormatDuration(run.completionTimeSec),
                MFR:FormatTimestamp(run.date),
                deathStr
            )
        else
            -- Non-M+ run: show dungeon name, difficulty, date
            local diffStr = run.difficultyName and run.difficultyName ~= "" and (" |cffaaaaaa(" .. run.difficultyName .. ")|r") or ""
            line = string.format("%s%s  -  %s",
                run.dungeonName or "Unknown",
                diffStr,
                MFR:FormatTimestamp(run.date)
            )
        end
        historyText = historyText .. line .. "\n"
    end

    if historyText == "" then
        historyText = "|cff888888No run history recorded for this environment.|r"
    end

    df.historyScroll.text:SetText(historyText)

    -- Action buttons
    local isFav = envData.status == MFR.STATUS.FAVORITE
    local isBL  = envData.status == MFR.STATUS.BLACKLIST
    df.favBtn:SetText(isFav and "Unfavorite" or "Favorite")
    df.blBtn:SetText(isBL and "Unblacklist" or "Blacklist")

    df.starWidget:SetRating(envData.rating or 0)

    df:Show()
end

function MFR:CreateDetailFrame()
    local df = CreateFrame("Frame", "MFRDetailFrame", UIParent, "BackdropTemplate")
    df:SetSize(480, 420)
    df:SetPoint("CENTER", 200, 0)
    df:SetFrameStrata("DIALOG")
    df:SetFrameLevel(50)
    df:SetMovable(true)
    df:EnableMouse(true)
    df:RegisterForDrag("LeftButton")
    df:SetScript("OnDragStart", df.StartMoving)
    df:SetScript("OnDragStop", df.StopMovingOrSizing)
    df:SetClampedToScreen(true)

    df:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    df:SetBackdropColor(0.08, 0.08, 0.12, 1.0)

    tinsert(UISpecialFrames, "MFRDetailFrame")

    -- Click-outside-to-close overlay
    df.overlay = MFR:CreateClickOutsideOverlay(df)

    local closeBtn = CreateFrame("Button", nil, df, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    df.title = df:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    df.title:SetPoint("TOPLEFT", 16, -16)

    -- Info line: Status | Runs (no rating — that's handled by the star widget)
    df.infoText = df:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    df.infoText:SetPoint("TOPLEFT", 16, -38)

    -- "Edit Rating:" label + star widget
    local ratingLabel = df:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ratingLabel:SetPoint("TOPLEFT", 16, -58)
    ratingLabel:SetText("Edit Rating:")

    df.starWidget = MFR:CreateStarWidget(df, 22, 3, true, function(rating)
        if df.playerKey and df.env then
            MFR:SetRating(df.playerKey, df.env, rating)
            MFR:RefreshMainFrame()
        end
    end)
    df.starWidget:SetPoint("LEFT", ratingLabel, "RIGHT", 8, 0)

    -- Row 1: Favorite, Blacklist, Remove
    df.favBtn = CreateFrame("Button", nil, df, "UIPanelButtonTemplate")
    df.favBtn:SetSize(110, 24)
    df.favBtn:SetPoint("TOPLEFT", 16, -84)
    df.favBtn:SetScript("OnClick", function()
        if df.playerKey and df.env then
            MFR:ToggleFavorite(df.playerKey, df.env)
            MFR:ShowPlayerDetail(df.playerKey, df.env)
            MFR:RefreshMainFrame()
        end
    end)

    df.blBtn = CreateFrame("Button", nil, df, "UIPanelButtonTemplate")
    df.blBtn:SetSize(110, 24)
    df.blBtn:SetPoint("LEFT", df.favBtn, "RIGHT", 8, 0)
    df.blBtn:SetScript("OnClick", function()
        if df.playerKey and df.env then
            MFR:ToggleBlacklist(df.playerKey, df.env)
            MFR:ShowPlayerDetail(df.playerKey, df.env)
            MFR:RefreshMainFrame()
        end
    end)

    df.removeBtn = CreateFrame("Button", nil, df, "UIPanelButtonTemplate")
    df.removeBtn:SetSize(80, 24)
    df.removeBtn:SetPoint("LEFT", df.blBtn, "RIGHT", 8, 0)
    df.removeBtn:SetText("|cffff4444Remove|r")
    df.removeBtn:SetScript("OnClick", function()
        if df.playerKey and df.env then
            StaticPopupDialogs["MFR_DELETE_CONFIRM"] = {
                text = "Remove this player's " .. (MFR.ENV_DISPLAY[df.env] and MFR.ENV_DISPLAY[df.env].label or df.env) .. " data?",
                button1 = "Yes",
                button2 = "No",
                OnAccept = function()
                    MFR:DeletePlayerEnv(df.playerKey, df.env)
                    df:Hide()
                    MFR:RefreshMainFrame()
                    MFR:Print("Player environment data removed.")
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
            }
            StaticPopup_Show("MFR_DELETE_CONFIRM")
        end
    end)

    -- Row 2: Whisper, Invite
    df.whisperBtn = CreateFrame("Button", nil, df, "UIPanelButtonTemplate")
    df.whisperBtn:SetSize(110, 24)
    df.whisperBtn:SetPoint("TOPLEFT", 16, -112)
    df.whisperBtn:SetText("Whisper")
    df.whisperBtn:SetScript("OnClick", function()
        if df.playerKey then
            local name, realm = MFR:SplitPlayerKey(df.playerKey)
            ChatFrame_OpenChat("/w " .. name .. "-" .. realm .. " ")
        end
    end)

    df.inviteBtn = CreateFrame("Button", nil, df, "UIPanelButtonTemplate")
    df.inviteBtn:SetSize(110, 24)
    df.inviteBtn:SetPoint("LEFT", df.whisperBtn, "RIGHT", 8, 0)
    df.inviteBtn:SetText("Invite")
    df.inviteBtn:SetScript("OnClick", function()
        if df.playerKey then
            InviteUnit(df.playerKey)
        end
    end)

    -- Notes
    local notesLabel = df:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    notesLabel:SetPoint("TOPLEFT", 16, -144)
    notesLabel:SetText("Notes:")

    df.notesBox = CreateFrame("EditBox", nil, df, "InputBoxTemplate")
    df.notesBox:SetSize(430, 22)
    df.notesBox:SetPoint("TOPLEFT", 16, -162)
    df.notesBox:SetAutoFocus(false)
    df.notesBox:SetMaxLetters(500)
    df.notesBox:SetScript("OnEnterPressed", function(self)
        if df.playerKey and df.env then
            MFR:SetNotes(df.playerKey, df.env, self:GetText())
            MFR:RefreshMainFrame()
        end
        self:ClearFocus()
    end)
    df.notesBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    df.notesBox:SetScript("OnEditFocusLost", function(self)
        if df.playerKey and df.env then
            MFR:SetNotes(df.playerKey, df.env, self:GetText())
            MFR:RefreshMainFrame()
        end
    end)

    -- Run history
    local histLabel = df:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    histLabel:SetPoint("TOPLEFT", 16, -192)
    histLabel:SetText("Run History:")

    local histScroll = CreateFrame("ScrollFrame", "MFRHistoryScroll", df, "UIPanelScrollFrameTemplate")
    histScroll:SetPoint("TOPLEFT", 16, -210)
    histScroll:SetPoint("BOTTOMRIGHT", -32, 16)

    local histContent = CreateFrame("Frame", nil, histScroll)
    histContent:SetSize(420, 1)
    histScroll:SetScrollChild(histContent)

    local histText = histContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    histText:SetPoint("TOPLEFT")
    histText:SetWidth(420)
    histText:SetJustifyH("LEFT")
    histText:SetJustifyV("TOP")
    histText:SetWordWrap(true)

    histScroll.text = histText
    df.historyScroll = histScroll

    -- Save notes when the panel is closed by any means
    df:SetScript("OnHide", function(self)
        if self.playerKey and self.env and self.notesBox then
            MFR:SetNotes(self.playerKey, self.env, self.notesBox:GetText())
            MFR:RefreshMainFrame()
        end
        if self.overlay then self.overlay:Hide() end
    end)

    df:SetScript("OnShow", function(self)
        if self.overlay then self.overlay:Show() end
    end)

    df:Hide()
    return df
end

----------------------------------------------------------------------
-- Add Player Form
----------------------------------------------------------------------

local CLASS_OPTIONS = {
    { value = "UNKNOWN",     label = "Unknown",       plain = "Unknown" },
    { value = "WARRIOR",     label = "Warrior",       plain = "Warrior" },
    { value = "PALADIN",     label = "Paladin",       plain = "Paladin" },
    { value = "HUNTER",      label = "Hunter",        plain = "Hunter" },
    { value = "ROGUE",       label = "Rogue",         plain = "Rogue" },
    { value = "PRIEST",      label = "Priest",        plain = "Priest" },
    { value = "DEATHKNIGHT", label = "Death Knight",  plain = "Death Knight" },
    { value = "SHAMAN",      label = "Shaman",        plain = "Shaman" },
    { value = "MAGE",        label = "Mage",          plain = "Mage" },
    { value = "WARLOCK",     label = "Warlock",       plain = "Warlock" },
    { value = "MONK",        label = "Monk",          plain = "Monk" },
    { value = "DRUID",       label = "Druid",         plain = "Druid" },
    { value = "DEMONHUNTER", label = "Demon Hunter",  plain = "Demon Hunter" },
    { value = "EVOKER",      label = "Evoker",        plain = "Evoker" },
}

function MFR:ShowAddPlayerForm()
    if not self.addPlayerForm then
        self.addPlayerForm = self:CreateAddPlayerForm()
    end
    self:ResetAddPlayerForm()
    self.addPlayerForm:Show()
end

function MFR:ResetAddPlayerForm()
    local af = self.addPlayerForm
    if not af then return end

    af.nameBox:SetText("")
    af.realmBox:SetText(GetNormalizedRealmName() or "")
    af.classDropdown.selectedValue = "UNKNOWN"
    af.classDropdown.label:SetText("Unknown")
    af.envDropdown.selectedValue = MFR.ENV.MYTHICPLUS
    af.envDropdown.label:SetText("M+")
    af.roleDropdown.selectedValue = "DAMAGER"
    af.roleDropdown.label:SetText("DPS")
    af._selectedStatus = MFR.STATUS.NEUTRAL
    self:UpdateAddFormStatusButtons(af)
    af.starWidget:SetRating(0)
    af._currentRating = 0
    af.keyBox:SetText("")
    af.keyRow:Show()
    af.notesBox:SetText("")
    af.nameBox:SetFocus()
end

function MFR:UpdateAddFormStatusButtons(af)
    local status = af._selectedStatus
    if status == MFR.STATUS.FAVORITE then
        af.favBtn:SetBackdropBorderColor(0.2, 0.9, 0.2, 1.0)
        af.blBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        af.neutralBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
    elseif status == MFR.STATUS.BLACKLIST then
        af.favBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        af.blBtn:SetBackdropBorderColor(0.9, 0.2, 0.2, 1.0)
        af.neutralBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
    else
        af.favBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        af.blBtn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        af.neutralBtn:SetBackdropBorderColor(0.6, 0.6, 0.6, 1.0)
    end
end

function MFR:CreateAddPlayerForm()
    local af = CreateFrame("Frame", "MFRAddPlayerForm", UIParent, "BackdropTemplate")
    af:SetSize(380, 340)
    af:SetPoint("CENTER", 0, 50)
    af:SetFrameStrata("DIALOG")
    af:SetFrameLevel(50)
    af:SetMovable(true)
    af:EnableMouse(true)
    af:RegisterForDrag("LeftButton")
    af:SetScript("OnDragStart", af.StartMoving)
    af:SetScript("OnDragStop", af.StopMovingOrSizing)
    af:SetClampedToScreen(true)

    af:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    af:SetBackdropColor(0.08, 0.08, 0.12, 1.0)

    tinsert(UISpecialFrames, "MFRAddPlayerForm")

    -- Click-outside overlay
    af.overlay = self:CreateClickOutsideOverlay(af)

    local closeBtn = CreateFrame("Button", nil, af, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- Title
    af.title = af:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    af.title:SetPoint("TOPLEFT", 16, -16)
    af.title:SetText("|cffFFD640Add Player|r")

    local yOff = -42  -- running y offset
    local LEFT = 16
    local RIGHT_COL = 200

    ------------------------------------------------
    -- Row: Name + Realm
    ------------------------------------------------
    local nameLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", LEFT, yOff)
    nameLabel:SetText("Name:")

    af.nameBox = CreateFrame("EditBox", nil, af, "InputBoxTemplate")
    af.nameBox:SetSize(156, 22)
    af.nameBox:SetPoint("TOPLEFT", LEFT, yOff - 16)
    af.nameBox:SetAutoFocus(false)
    af.nameBox:SetMaxLetters(40)

    local realmLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    realmLabel:SetPoint("TOPLEFT", RIGHT_COL, yOff)
    realmLabel:SetText("Realm:")

    af.realmBox = CreateFrame("EditBox", nil, af, "InputBoxTemplate")
    af.realmBox:SetSize(156, 22)
    af.realmBox:SetPoint("TOPLEFT", RIGHT_COL, yOff - 16)
    af.realmBox:SetAutoFocus(false)
    af.realmBox:SetMaxLetters(40)

    yOff = yOff - 46

    ------------------------------------------------
    -- Row: Class + Environment
    ------------------------------------------------
    local classLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    classLabel:SetPoint("TOPLEFT", LEFT, yOff)
    classLabel:SetText("Class:")

    af.classDropdown = self:CreateFilterDropdown(af, 156, CLASS_OPTIONS, function(value)
        af.classDropdown.selectedValue = value
    end)
    af.classDropdown:SetPoint("TOPLEFT", LEFT, yOff - 16)

    local envLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    envLabel:SetPoint("TOPLEFT", RIGHT_COL, yOff)
    envLabel:SetText("Environment:")

    local envOptions = {}
    for _, envKey in ipairs(MFR.ENV_LIST) do
        local info = MFR.ENV_DISPLAY[envKey]
        table.insert(envOptions, { value = envKey, label = info.label, plain = info.label })
    end

    af.envDropdown = self:CreateFilterDropdown(af, 156, envOptions, function(value)
        af.envDropdown.selectedValue = value
        -- Show/hide best key field based on environment
        if value == MFR.ENV.MYTHICPLUS then
            af.keyRow:Show()
        else
            af.keyRow:Hide()
        end
    end)
    af.envDropdown:SetPoint("TOPLEFT", RIGHT_COL, yOff - 16)

    yOff = yOff - 46

    ------------------------------------------------
    -- Row: Role + Status
    ------------------------------------------------
    local roleLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    roleLabel:SetPoint("TOPLEFT", LEFT, yOff)
    roleLabel:SetText("Role:")

    af.roleDropdown = self:CreateFilterDropdown(af, 110, {
        { value = "TANK",    label = "Tank",   plain = "Tank" },
        { value = "HEALER",  label = "Healer", plain = "Healer" },
        { value = "DAMAGER", label = "DPS",    plain = "DPS" },
    }, function(value)
        af.roleDropdown.selectedValue = value
    end)
    af.roleDropdown:SetPoint("TOPLEFT", LEFT, yOff - 16)

    local statusLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    statusLabel:SetPoint("TOPLEFT", RIGHT_COL, yOff)
    statusLabel:SetText("Status:")

    af._selectedStatus = MFR.STATUS.NEUTRAL

    -- Status toggle buttons
    local function CreateStatusToggle(parent, x, y, w, text, statusValue)
        local btn = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        btn:SetSize(w, 22)
        btn:SetPoint("TOPLEFT", x, y)
        btn:EnableMouse(true)
        btn:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true, tileSize = 16, edgeSize = 12,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        btn:SetBackdropColor(0.07, 0.07, 0.10, 0.9)
        btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)

        local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER")
        label:SetText(text)

        btn:SetScript("OnMouseDown", function()
            af._selectedStatus = statusValue
            MFR:UpdateAddFormStatusButtons(af)
        end)
        btn:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.12, 0.12, 0.18, 1.0)
        end)
        btn:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0.07, 0.07, 0.10, 0.9)
        end)

        return btn
    end

    af.neutralBtn = CreateStatusToggle(af, RIGHT_COL, yOff - 16, 50, "Neutral", MFR.STATUS.NEUTRAL)
    af.favBtn     = CreateStatusToggle(af, RIGHT_COL + 54, yOff - 16, 50, "|cff33ee33Fav|r", MFR.STATUS.FAVORITE)
    af.blBtn      = CreateStatusToggle(af, RIGHT_COL + 108, yOff - 16, 50, "|cffee3333BL|r", MFR.STATUS.BLACKLIST)

    yOff = yOff - 46

    ------------------------------------------------
    -- Row: Rating + Best Key
    ------------------------------------------------
    local ratingLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ratingLabel:SetPoint("TOPLEFT", LEFT, yOff)
    ratingLabel:SetText("Rating:")

    af._currentRating = 0
    af.starWidget = self:CreateStarWidget(af, 20, 3, true, function(rating)
        af._currentRating = rating
    end)
    af.starWidget:SetPoint("TOPLEFT", LEFT, yOff - 18)

    -- Best key (M+ only)
    af.keyRow = CreateFrame("Frame", nil, af)
    af.keyRow:SetSize(160, 40)
    af.keyRow:SetPoint("TOPLEFT", RIGHT_COL, yOff)

    local keyLabel = af.keyRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    keyLabel:SetPoint("TOPLEFT", 0, 0)
    keyLabel:SetText("Best Key:")

    af.keyBox = CreateFrame("EditBox", nil, af.keyRow, "InputBoxTemplate")
    af.keyBox:SetSize(50, 22)
    af.keyBox:SetPoint("TOPLEFT", 0, -16)
    af.keyBox:SetAutoFocus(false)
    af.keyBox:SetNumeric(true)
    af.keyBox:SetMaxLetters(3)
    af.keyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    af.keyBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    yOff = yOff - 46

    ------------------------------------------------
    -- Row: Notes
    ------------------------------------------------
    local notesLabel = af:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    notesLabel:SetPoint("TOPLEFT", LEFT, yOff)
    notesLabel:SetText("Notes:")

    af.notesBox = CreateFrame("EditBox", nil, af, "InputBoxTemplate")
    af.notesBox:SetSize(340, 22)
    af.notesBox:SetPoint("TOPLEFT", LEFT, yOff - 16)
    af.notesBox:SetAutoFocus(false)
    af.notesBox:SetMaxLetters(500)
    af.notesBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    af.notesBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    yOff = yOff - 46

    ------------------------------------------------
    -- Save + Cancel buttons
    ------------------------------------------------
    local saveBtn = CreateFrame("Button", nil, af, "UIPanelButtonTemplate")
    saveBtn:SetSize(100, 26)
    saveBtn:SetPoint("TOPLEFT", LEFT, yOff)
    saveBtn:SetText("Save")
    saveBtn:SetScript("OnClick", function()
        MFR:SaveAddPlayerForm()
    end)

    local cancelBtn = CreateFrame("Button", nil, af, "UIPanelButtonTemplate")
    cancelBtn:SetSize(100, 26)
    cancelBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    cancelBtn:SetText("Cancel")
    cancelBtn:SetScript("OnClick", function()
        af:Hide()
    end)

    -- Tab order for edit boxes
    af.nameBox:SetScript("OnTabPressed", function() af.realmBox:SetFocus() end)
    af.realmBox:SetScript("OnTabPressed", function() af.notesBox:SetFocus() end)

    af:SetScript("OnShow", function(self)
        if self.overlay then self.overlay:Show() end
    end)
    af:SetScript("OnHide", function(self)
        if self.overlay then self.overlay:Hide() end
    end)

    af:Hide()
    return af
end

function MFR:SaveAddPlayerForm()
    local af = self.addPlayerForm
    if not af then return end

    local name = strtrim(af.nameBox:GetText())
    local realm = strtrim(af.realmBox:GetText())

    if name == "" then
        self:Print("Name is required.")
        af.nameBox:SetFocus()
        return
    end
    if realm == "" then
        realm = GetNormalizedRealmName() or "UnknownRealm"
    end

    -- Strip spaces from realm (WoW uses no-space realm names internally)
    realm = realm:gsub(" ", "")

    local classToken = af.classDropdown.selectedValue or "UNKNOWN"
    local env = af.envDropdown.selectedValue or MFR.ENV.MYTHICPLUS
    local role = af.roleDropdown.selectedValue or "DAMAGER"
    local status = af._selectedStatus or MFR.STATUS.NEUTRAL
    local rating = af._currentRating
    local bestKey = tonumber(af.keyBox:GetText()) or 0
    local notes = af.notesBox:GetText() or ""

    -- Create the player + env record
    local envData, key = self:GetOrCreateEnvData(name, realm, classToken, env, role)
    if not envData or not key then
        self:Print("Error creating player record.")
        return
    end

    -- Apply rating (0 means no rating)
    if rating and rating > 0 then
        self:SetRating(key, env, rating)
    end

    -- Apply status
    if status == MFR.STATUS.FAVORITE then
        self:SetStatus(key, env, MFR.STATUS.FAVORITE)
    elseif status == MFR.STATUS.BLACKLIST then
        self:SetStatus(key, env, MFR.STATUS.BLACKLIST)
    end

    -- Apply best key (M+ only)
    if env == MFR.ENV.MYTHICPLUS and bestKey > 0 then
        envData.highestKeyTogether = bestKey
    end

    -- Apply notes
    if notes ~= "" then
        self:SetNotes(key, env, notes)
    end

    self:Print("Added " .. name .. "-" .. realm .. " (" .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. ")")
    self:RefreshMainFrame()
    af:Hide()
end

----------------------------------------------------------------------
-- Recent Encounters Panel
----------------------------------------------------------------------

local RECENT_WIDTH = 540
local RECENT_HEIGHT = 440
local RECENT_ROW_HEIGHT = 26
local RECENT_GROUP_SPACING = 8

function MFR:ShowRecentPanel()
    if not self.recentPanel then
        self.recentPanel = self:CreateRecentPanel()
    end
    self:RefreshRecentPanel()
    self.recentPanel:Show()
end

function MFR:CreateRecentPanel()
    local rf = CreateFrame("Frame", "MFRRecentPanel", UIParent, "BackdropTemplate")
    rf:SetSize(RECENT_WIDTH, RECENT_HEIGHT)
    rf:SetPoint("CENTER", 0, 0)
    rf:SetFrameStrata("DIALOG")
    rf:SetFrameLevel(50)
    rf:SetMovable(true)
    rf:EnableMouse(true)
    rf:RegisterForDrag("LeftButton")
    rf:SetScript("OnDragStart", rf.StartMoving)
    rf:SetScript("OnDragStop", rf.StopMovingOrSizing)
    rf:SetClampedToScreen(true)

    rf:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    rf:SetBackdropColor(0.06, 0.06, 0.10, 1.0)

    tinsert(UISpecialFrames, "MFRRecentPanel")

    -- Click-outside-to-close overlay
    rf.overlay = MFR:CreateClickOutsideOverlay(rf)

    rf:SetScript("OnShow", function(self)
        if self.overlay then self.overlay:Show() end
    end)
    rf:SetScript("OnHide", function(self)
        if self.overlay then self.overlay:Hide() end
    end)

    -- Close
    local closeBtn = CreateFrame("Button", nil, rf, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- Title
    rf.title = rf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    rf.title:SetPoint("TOPLEFT", 16, -16)
    rf.title:SetText("|cffFFD640Recent Encounters|r")

    -- Scrollable content
    local scrollFrame = CreateFrame("ScrollFrame", "MFRRecentScroll", rf, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 14, -42)
    scrollFrame:SetPoint("BOTTOMRIGHT", -32, 14)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(RECENT_WIDTH - 60)
    content:SetHeight(1) -- dynamic
    scrollFrame:SetScrollChild(content)

    rf.content = content
    rf.scrollFrame = scrollFrame

    rf:Hide()
    return rf
end

function MFR:RefreshRecentPanel()
    local rf = self.recentPanel
    if not rf then return end

    local content = rf.content

    -- Clear old children
    if content.children then
        for _, child in ipairs(content.children) do
            child:Hide()
            child:SetParent(nil)
        end
    end
    content.children = {}

    -- Hide previous empty text if it exists
    if content.emptyText then
        content.emptyText:Hide()
    end

    local encounters = self:GetRecentEncounters()
    local contentWidth = RECENT_WIDTH - 60
    local yOffset = 0

    if #encounters == 0 then
        local emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        emptyText:SetPoint("TOP", 0, -20)
        emptyText:SetText("No recent encounters recorded.\nRun some content and your groups will appear here.")
        emptyText:SetJustifyH("CENTER")
        content.emptyText = emptyText

        local holder = CreateFrame("Frame", nil, content)
        holder:SetSize(1, 1)
        table.insert(content.children, holder)
        content:SetHeight(80)
        return
    end

    for i, encounter in ipairs(encounters) do
        -- Group header
        local header = CreateFrame("Frame", nil, content)
        header:SetSize(contentWidth, 22)
        header:SetPoint("TOPLEFT", 0, -yOffset)
        table.insert(content.children, header)

        local headerBg = header:CreateTexture(nil, "BACKGROUND")
        headerBg:SetAllPoints()
        headerBg:SetColorTexture(0.15, 0.25, 0.40, 0.4)

        -- Build header: "EnvLabel [details] - DungeonName"
        local envLabel = MFR:GetEnvLabel(encounter.env or MFR.ENV.DUNGEON)
        local headerStr

        if encounter.env == MFR.ENV.MYTHICPLUS then
            -- M+: "M+ +12 - Dungeon Name  Timed/Depleted"
            local keyStr = (encounter.keyLevel and encounter.keyLevel > 0)
                and (" |cffFFD640+" .. encounter.keyLevel .. "|r") or ""
            local timedStr = ""
            if encounter.timed == true then
                timedStr = "  |cff00ff00Timed|r"
            elseif encounter.timed == false then
                timedStr = "  |cffff4444Depleted|r"
            end
            headerStr = envLabel .. keyStr .. "  -  " .. (encounter.dungeonName or "Unknown") .. timedStr
        else
            -- Non-M+: "Normal Dungeon - The Blinding Vale"
            local diffPrefix = ""
            if encounter.difficultyName and encounter.difficultyName ~= "" then
                diffPrefix = encounter.difficultyName .. " "
            end
            headerStr = diffPrefix .. envLabel .. "  -  " .. (encounter.dungeonName or "Unknown")
        end

        local headerText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        headerText:SetPoint("LEFT", 6, 0)
        headerText:SetText(headerStr)

        local dateText = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        dateText:SetPoint("RIGHT", -6, 0)
        dateText:SetText(MFR:FormatTimestamp(encounter.date))

        yOffset = yOffset + 24

        -- Member rows
        local members = encounter.members or {}
        for j, member in ipairs(members) do
            local ROW_H = 30
            local row = CreateFrame("Frame", nil, content)
            row:SetSize(contentWidth, ROW_H)
            row:SetPoint("TOPLEFT", 0, -yOffset)
            table.insert(content.children, row)

            -- Alternating row bg
            local rowBg = row:CreateTexture(nil, "BACKGROUND")
            rowBg:SetAllPoints()
            if j % 2 == 0 then
                rowBg:SetColorTexture(0.10, 0.10, 0.15, 0.4)
            else
                rowBg:SetColorTexture(0, 0, 0, 0)
            end

            -- Role icon
            if MFR.ROLE_TEXCOORDS[member.role] then
                local roleIcon = row:CreateTexture(nil, "ARTWORK")
                roleIcon:SetSize(14, 14)
                roleIcon:SetPoint("LEFT", 4, 0)
                MFR:SetRoleIcon(roleIcon, member.role)
            end

            -- Name (class colored)
            local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameText:SetPoint("LEFT", 22, 0)
            nameText:SetWidth(120)
            nameText:SetJustifyH("LEFT")
            nameText:SetWordWrap(false)
            nameText:SetText(MFR:ClassColorText(member.name or "??", member.class or "UNKNOWN"))

            local playerKey = member.key or MFR:PlayerKey(member.name, member.realm)
            local encEnv = encounter.env or MFR.ENV.DUNGEON
            local envData = MFR:GetEnvData(playerKey, encEnv)

            -- Inline star rating widget (instant save)
            local starWidget = MFR:CreateStarWidget(row, 14, 1, true, function(rating)
                local ok, err = pcall(function()
                    MFR:GetOrCreateEnvData(member.name, member.realm, member.class, encEnv, member.role)
                    MFR:SetRating(playerKey, encEnv, rating)
                end)
                if not ok then
                    MFR:Print("|cffff4444Error rating " .. (member.name or "?") .. ": " .. tostring(err) .. "|r")
                end
                MFR:RefreshMainFrame()
            end)
            starWidget:SetPoint("LEFT", 148, 0)
            starWidget:SetRating((envData and envData.rating) or 0)

            -- Favorite button
            local favBtn = CreateFrame("Button", nil, row)
            favBtn:SetSize(20, 20)
            favBtn:SetPoint("LEFT", 240, 0)
            local favTex = favBtn:CreateTexture(nil, "ARTWORK")
            favTex:SetAllPoints()
            if envData and envData.status == MFR.STATUS.FAVORITE then
                MFR:SetStatusIcon(favTex, MFR.STATUS.FAVORITE)
            else
                MFR:SetStatusButtonDimmed(favTex, true)
            end
            favBtn:SetScript("OnClick", function()
                MFR:GetOrCreateEnvData(member.name, member.realm, member.class, encEnv, member.role)
                MFR:ToggleFavorite(playerKey, encEnv)
                MFR:RefreshRecentPanel()
                MFR:RefreshMainFrame()
            end)
            favBtn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("Favorite", 0.2, 0.9, 0.2)
                GameTooltip:Show()
            end)
            favBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            -- Blacklist button
            local blBtn = CreateFrame("Button", nil, row)
            blBtn:SetSize(20, 20)
            blBtn:SetPoint("LEFT", 268, 0)
            local blTex = blBtn:CreateTexture(nil, "ARTWORK")
            blTex:SetAllPoints()
            if envData and envData.status == MFR.STATUS.BLACKLIST then
                MFR:SetStatusIcon(blTex, MFR.STATUS.BLACKLIST)
            else
                MFR:SetStatusButtonDimmed(blTex, false)
            end
            blBtn:SetScript("OnClick", function()
                MFR:GetOrCreateEnvData(member.name, member.realm, member.class, encEnv, member.role)
                MFR:ToggleBlacklist(playerKey, encEnv)
                MFR:RefreshRecentPanel()
                MFR:RefreshMainFrame()
            end)
            blBtn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("Blacklist", 0.9, 0.2, 0.2)
                GameTooltip:Show()
            end)
            blBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            yOffset = yOffset + ROW_H
        end

        yOffset = yOffset + RECENT_GROUP_SPACING
    end

    content:SetHeight(math.max(yOffset, 50))
end
