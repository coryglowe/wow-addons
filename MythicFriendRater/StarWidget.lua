----------------------------------------------------------------------
-- MFR - StarWidget.lua
-- Reusable 5-star hover rating widget
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

-- Star colors
local STAR_FILLED_COLOR  = { r = 1.0, g = 0.82, b = 0.0 }  -- Gold
local STAR_EMPTY_COLOR   = { r = 0.5, g = 0.45, b = 0.3 }  -- Warm gray (visible outline)
local STAR_HOVER_COLOR   = { r = 1.0, g = 0.95, b = 0.5 }   -- Light gold (hover preview)

----------------------------------------------------------------------
-- CreateStarWidget
-- Creates a 5-star interactive rating widget
-- Args:
--   parent   = parent frame
--   size     = pixel size per star (default 20)
--   spacing  = pixels between stars (default 2)
--   interactive = allow clicking to set rating (default true)
--   onRatingChanged = callback(rating) when user clicks a star
-- Returns: the widget frame with methods :SetRating(n), :GetRating(), :SetInteractive(bool)
----------------------------------------------------------------------

function MFR:CreateStarWidget(parent, size, spacing, interactive, onRatingChanged)
    size = size or 20
    spacing = spacing or 2
    if interactive == nil then interactive = true end

    local totalWidth = (size * MFR.MAX_RATING) + (spacing * (MFR.MAX_RATING - 1))

    local widget = CreateFrame("Frame", nil, parent)
    widget:SetSize(totalWidth, size)

    widget.stars = {}
    widget.currentRating = 0
    widget.hoverRating = 0
    widget.isInteractive = interactive
    widget.onRatingChanged = onRatingChanged

    for i = 1, MFR.MAX_RATING do
        local starBtn = CreateFrame("Button", nil, widget)
        starBtn:SetSize(size, size)
        starBtn:SetPoint("LEFT", (i - 1) * (size + spacing), 0)

        -- Star texture - use a reliable built-in texture
        local tex = starBtn:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        tex:SetTexture("Interface\\COMMON\\ReputationStar")
        tex:SetTexCoord(0, 0.5, 0, 0.5)

        starBtn.tex = tex
        starBtn.index = i

        -- Hover highlight
        local highlight = starBtn:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.15)

        if interactive then
            starBtn:EnableMouse(true)

            starBtn:SetScript("OnEnter", function(self)
                widget.hoverRating = self.index
                MFR:UpdateStarDisplay(widget, self.index, true)

                -- Tooltip
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(self.index .. " / " .. MFR.MAX_RATING)
                GameTooltip:Show()
            end)

            starBtn:SetScript("OnLeave", function(self)
                widget.hoverRating = 0
                MFR:UpdateStarDisplay(widget, widget.currentRating, false)
                GameTooltip:Hide()
            end)

            starBtn:SetScript("OnClick", function(self)
                local newRating = self.index
                -- Clicking the same rating again clears it
                if newRating == widget.currentRating then
                    newRating = 0
                end
                widget.currentRating = newRating
                MFR:UpdateStarDisplay(widget, newRating, false)
                if widget.onRatingChanged then
                    widget.onRatingChanged(newRating > 0 and newRating or nil)
                end
            end)
        else
            starBtn:EnableMouse(false)
        end

        widget.stars[i] = starBtn
    end

    -- Public methods
    function widget:SetRating(rating)
        self.currentRating = rating or 0
        MFR:UpdateStarDisplay(self, self.currentRating, false)
    end

    function widget:GetRating()
        return self.currentRating > 0 and self.currentRating or nil
    end

    function widget:SetInteractive(enabled)
        self.isInteractive = enabled
        for _, star in ipairs(self.stars) do
            star:EnableMouse(enabled)
        end
    end

    -- Initial display
    MFR:UpdateStarDisplay(widget, 0, false)

    return widget
end

----------------------------------------------------------------------
-- Update star visuals
----------------------------------------------------------------------

function MFR:UpdateStarDisplay(widget, fillCount, isHover)
    for i, starBtn in ipairs(widget.stars) do
        local tex = starBtn.tex
        if i <= fillCount then
            if isHover then
                tex:SetVertexColor(STAR_HOVER_COLOR.r, STAR_HOVER_COLOR.g, STAR_HOVER_COLOR.b)
            else
                tex:SetVertexColor(STAR_FILLED_COLOR.r, STAR_FILLED_COLOR.g, STAR_FILLED_COLOR.b)
            end
            tex:SetAlpha(1.0)
        else
            tex:SetVertexColor(STAR_EMPTY_COLOR.r, STAR_EMPTY_COLOR.g, STAR_EMPTY_COLOR.b)
            tex:SetAlpha(0.75)
        end
    end
end

----------------------------------------------------------------------
-- Static star display (non-interactive, for list rows, tooltips, etc.)
-- Returns a formatted string with colored star characters
----------------------------------------------------------------------

function MFR:GetStarString(rating, maxStars)
    maxStars = maxStars or MFR.MAX_RATING
    rating = rating or 0

    local filled = "|cffffcc00"  -- Gold
    local empty  = "|cff807050"  -- Warm brown (visible against dark bg)

    local str = ""
    for i = 1, maxStars do
        if i <= rating then
            str = str .. filled .. "*|r"
        else
            str = str .. empty .. "*|r"
        end
    end
    return str
end

-- Get color for a rating value (for gradient display)
function MFR:GetRatingColor(rating)
    if not rating or rating == 0 then
        return 0.5, 0.5, 0.5 -- Gray for unrated
    elseif rating <= 1 then
        return 0.9, 0.2, 0.2 -- Red
    elseif rating <= 2 then
        return 0.9, 0.5, 0.2 -- Orange
    elseif rating <= 3 then
        return 0.9, 0.9, 0.2 -- Yellow
    elseif rating <= 4 then
        return 0.5, 0.9, 0.2 -- Light green
    else
        return 0.2, 0.9, 0.2 -- Green
    end
end
