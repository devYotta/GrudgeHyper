-- GrudgeHyper UI/Tabs/OverviewParts.lua
-- Building blocks of the overview pages of Guild Vendetta and Bloodbound, with the layout of the Vengeance Hall's: a
-- banner, four number cards, two lists and two boxes of facts on an 800 wide page that scrolls.
local _, ns = ...

local Shared, Icons, Assets = ns.VengeanceUI, ns.Icons, ns.Assets

local Parts = { WIDTH = 800, GAP = 16, HERO_HEIGHT = 190, CARD_HEIGHT = 100, LIST_HEIGHT = 218, FACTS_HEIGHT = 132 }
Parts.COLUMN = (Parts.WIDTH - Parts.GAP) / 2
Parts.RIGHT = Parts.COLUMN + Parts.GAP
Parts.CARD_WIDTH = (Parts.WIDTH - 3 * Parts.GAP) / 4
Parts.CARDS_Y = -(Parts.HERO_HEIGHT + Parts.GAP)
Parts.LISTS_Y = Parts.CARDS_Y - Parts.CARD_HEIGHT - 24
Parts.FACTS_Y = Parts.LISTS_Y - 32 - Parts.LIST_HEIGHT - 24
Parts.PAGE_HEIGHT = -Parts.FACTS_Y + 32 + Parts.FACTS_HEIGHT + 8
Parts.ACCENTS = {
    gold = { 1.0, 0.76, 0.30 }, green = { 0.48, 0.88, 0.52 }, red = { 1.0, 0.34, 0.25 }, blue = { 0.58, 0.72, 1.0 },
}
Parts.HUGE_FONT = _G.GameFontNormalHuge and "GameFontNormalHuge" or "GameFontNormalLarge"
ns.OverviewParts = Parts

--- The scrolling page. Returns the scroll frame and the page on it.
function Parts.CreatePage(parent, name)
    local scroll = CreateFrame("ScrollFrame", ns.FRAME_PREFIX .. name, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -26, 0)
    local page = CreateFrame("Frame", nil, scroll)
    page:SetSize(Parts.WIDTH, Parts.PAGE_HEIGHT)
    scroll:SetScrollChild(page)
    return scroll, page
end

--- Tooltip plus optional click. title may be a function, and lines is a table or a function returning one.
function Parts.MakeInteractive(widgets, frame, title, lines, clickHint, onClick, anchor)
    frame:EnableMouse(true)
    local highlight
    if onClick then
        highlight = frame:CreateTexture(nil, "OVERLAY", nil, 6)
        highlight:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        highlight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        highlight:SetColorTexture(1, 0.85, 0.5, 0.07)
        highlight:Hide()
        frame:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then onClick() end
        end)
    end
    widgets.AddTooltip(frame, anchor or "ANCHOR_RIGHT", function(_, tooltip)
        if highlight then highlight:Show() end
        tooltip:SetText(type(title) == "function" and title() or title, 1, 0.82, 0.35)
        for _, line in ipairs(type(lines) == "function" and lines() or lines) do
            tooltip:AddLine(line, 0.88, 0.86, 0.80, true)
        end
        if clickHint then tooltip:AddLine(clickHint, 0.55, 0.85, 1.0, true) end
    end, highlight and function() highlight:Hide() end)
end

--- The banner's frame with its art. glow: color along the bottom edge while the image does not exist.
function Parts.CreateBanner(widgets, page, image, glow)
    local frame = widgets.CreateInset(page, 0, 0, Parts.WIDTH, Parts.HERO_HEIGHT)
    local hasArt = Shared.AddArt(frame, image, { 0, 1, 6 / 256, 250 / 256 }) ~= nil
    local shade = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
    shade:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    shade:SetColorTexture(0.05, 0.035, 0.03, hasArt and 0.25 or 0.80)
    ns.Fading.Add(shade)
    if not hasArt then
        for _, strip in ipairs({ { 44, 0.07 }, { 26, 0.09 }, { 10, 0.11 } }) do -- height, strength
            local ember = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
            ember:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
            ember:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
            ember:SetHeight(strip[1])
            ember:SetBlendMode("ADD")
            ember:SetColorTexture(glow[1], glow[2], glow[3], strip[2])
        end
    end
    return frame
end

--- A breathing glow with an emblem on it, at the left of the banner. Returns both.
function Parts.CreateCrest(frame, icon)
    local glow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    glow:SetSize(230, 230)
    glow:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
    if glow:SetTexture(Assets.VH_RANK_GLOW) == false then
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    end
    glow:SetBlendMode("ADD")
    glow:SetAlpha(0.35)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.25)
    fade:SetToAlpha(0.55)
    fade:SetDuration(2.4)
    fade:SetSmoothing("IN_OUT")
    pulse:Play()
    local crest = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    crest:SetSize(124, 124)
    crest:SetPoint("CENTER", frame, "TOPLEFT", 104, -74)
    Icons.Apply(crest, icon)
    return glow, crest
end

--- A light with a word below the crest. Returns the text and the light.
function Parts.CreateStatus(widgets, frame, fillTooltip)
    local area = CreateFrame("Frame", nil, frame)
    area:SetSize(176, 20)
    area:SetPoint("TOP", frame, "TOPLEFT", 104, -162)
    area:EnableMouse(true)
    widgets.AddTooltip(area, "ANCHOR_RIGHT", fillTooltip)
    local text = widgets.CreateText(area, "GameFontNormal", "CENTER", area, "CENTER", 10, 0, 150)
    text:SetJustifyH("CENTER")
    local light = area:CreateTexture(nil, "ARTWORK")
    light:SetSize(24, 24)
    light:SetPoint("RIGHT", text, "CENTER", -38, 0)
    return text, light
end

--- Title, motto and the "?" of the banner.
function Parts.CreateTitle(widgets, frame, title, motto, fillHelp)
    widgets.CreateText(frame, Parts.HUGE_FONT, "TOPLEFT", frame, "TOPLEFT", 193, -30, 330):SetText("|cffffe2a0" .. title .. "|r")
    widgets.CreateText(frame, "GameFontHighlight", "TOPLEFT", frame, "TOPLEFT", 194, -66, 330):SetText(motto)
    local help = widgets.CreateButton(frame, 26, "?", nil, 24)
    help:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -14)
    widgets.AddTooltip(help, "ANCHOR_LEFT", function(_, tooltip) fillHelp(tooltip) end)
end

--- Three lines at the right end of the title: a large one, a caption and a detail.
function Parts.CreateStanding(widgets, frame)
    local large = widgets.CreateText(frame, Parts.HUGE_FONT, "TOPRIGHT", frame, "TOPRIGHT", -52, -26, 180)
    local caption = widgets.CreateText(frame, "GameFontNormalSmall", "TOPRIGHT", frame, "TOPRIGHT", -52, -54, 220)
    local detail = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPRIGHT", frame, "TOPRIGHT", -52, -70, 260)
    for _, text in ipairs({ large, caption, detail }) do text:SetJustifyH("RIGHT") end
    return large, caption, detail
end

--- An icon with a line on a dark backing, at the bottom of the text column. Returns the text.
function Parts.CreateFootnote(widgets, frame, icon, title, lines)
    local area = CreateFrame("Frame", nil, frame)
    area:SetSize(330, 24)
    area:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 190, 16)
    local image = area:CreateTexture(nil, "ARTWORK")
    image:SetSize(24, 24)
    image:SetPoint("LEFT", area, "LEFT", 0, 0)
    Icons.Apply(image, icon)
    local text = widgets.CreateText(area, "GameFontHighlightSmall", "LEFT", image, "RIGHT", 6, 0) -- as wide as its text
    local shade = area:CreateTexture(nil, "BACKGROUND")
    shade:SetPoint("TOPLEFT", area, "TOPLEFT", -6, 2)
    shade:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 10, -8)
    shade:SetColorTexture(0.04, 0.03, 0.025, 0.72)
    Parts.MakeInteractive(widgets, area, title, lines)
    return text
end

--- One of the four cards: icon and large number, caption below. Returns the number's text.
function Parts.CreateCard(widgets, page, index, icon, accent, caption, title, lines, clickHint, onClick)
    local width = Parts.CARD_WIDTH
    local card = widgets.CreateInset(page, (index - 1) * (width + Parts.GAP), Parts.CARDS_Y, width, Parts.CARD_HEIGHT)
    if not Shared.AddArt(card, Assets.VH_CARD, { 16 / 256, 240 / 256, 0, 1 }) then
        local tint = card:CreateTexture(nil, "BACKGROUND", nil, 1)
        tint:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -4)
        tint:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 4)
        tint:SetColorTexture(accent[1], accent[2], accent[3], 0.08)
    end
    local image = card:CreateTexture(nil, "ARTWORK")
    image:SetSize(56, 56)
    image:SetPoint("TOPLEFT", card, "TOPLEFT", 18, -12)
    Icons.Apply(image, icon)
    local value = widgets.CreateText(card, Parts.HUGE_FONT, "LEFT", image, "RIGHT", 16, 0, width - 102)
    value:SetTextColor(accent[1], accent[2], accent[3])
    local label = widgets.CreateText(card, "GameFontHighlightSmall", "BOTTOM", card, "BOTTOM", 0, 12, width - 16)
    label:SetJustifyH("CENTER")
    label:SetTextColor(0.77, 0.70, 0.56)
    label:SetText(caption)
    Parts.MakeInteractive(widgets, card, title, lines, clickHint, onClick)
    return value
end

--- A box with up to five labelled lines at the bottom. Returns their texts. isWide: as wide as the page, with the lines
--- in two columns.
function Parts.CreateFacts(widgets, page, x, title, labels, icons, isWide)
    local facts, perColumn = {}, isWide and math.ceil(#labels / 2) or #labels
    local width = isWide and Parts.WIDTH or Parts.COLUMN
    Shared.CreateHeading(widgets, page, x, Parts.FACTS_Y, width, title)
    local box = Shared.CreatePanel(widgets, page, x, Parts.FACTS_Y - 32, width, isWide and perColumn * 23 + 17 or Parts.FACTS_HEIGHT)
    local columns = { box, isWide and CreateFrame("Frame", nil, box) or nil }
    if isWide then
        columns[2]:SetSize(Parts.COLUMN, 10)
        columns[2]:SetPoint("TOPLEFT", box, "TOPLEFT", Parts.RIGHT, 0)
    end
    for i, label in ipairs(labels) do
        local panel, line = columns[math.ceil(i / perColumn)], (i - 1) % perColumn
        local y = -12 - line * 23
        local icon = panel:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y + 3)
        Icons.Apply(icon, icons[i])
        widgets.CreateText(panel, "GameFontNormalSmall", "TOPLEFT", panel, "TOPLEFT", 40, y, 96):SetText(label)
        facts[i] = widgets.CreateText(panel, "GameFontHighlightSmall", "TOPLEFT", panel, "TOPLEFT", 138, y, Parts.COLUMN - 152)
    end
    return facts
end
