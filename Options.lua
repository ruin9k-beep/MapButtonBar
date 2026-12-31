-- MapButtonBar: the options window. Every change applies right away.

local MBB = MapButtonBar
local C = MapButtonBarCompat or {}      -- filled in on WoW Forever only
local getn = C.getn or table.getn
local getglobal = C.getglobal or getglobal
local CreateFrame = C.CreateFrame or CreateFrame
local OnVerticalScroll = C.OnVerticalScroll or FauxScrollFrame_OnVerticalScroll
local ROWS, ROW_HEIGHT = 10, 22

local win            -- built the first time it opens
-- Where a button can be, with the column it gets in the list.
local PLACES = {
    { key = "box", text = "Box", x = 206 },
    { key = "map", text = "Minimap", x = 254 },
    { key = "hidden", text = "Hidden", x = 302 },
}
local rows, controls = {}, {}
local refreshing = false

local function Percent(v) return math.floor(v * 100 + 0.5) .. "%" end

local SLIDERS = {
    { key = "columns", text = "Buttons per row", min = 1, max = MBB.MAX_COLUMNS, step = 1 },
    { key = "scale", text = "Box size", min = 0.5, max = 1.5, step = 0.05, show = Percent },
    { key = "spacing", text = "Space between buttons", min = 0, max = 20, step = 1 },
    { key = "opacity", text = "Background", min = 0, max = 1, step = 0.05, show = Percent },
}

local function SliderText(def, value)
    local shown = def.show and def.show(value) or value
    getglobal("MapButtonBarOpt_" .. def.key .. "Text"):SetText(def.text .. ": " .. shown)
end

local function MakeSlider(def, x, y)
    local name = "MapButtonBarOpt_" .. def.key
    local s = CreateFrame("Slider", name, win, "OptionsSliderTemplate")
    s:SetWidth(160)
    s:SetHeight(16)
    s:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
    s:SetMinMaxValues(def.min, def.max)
    s:SetValueStep(def.step)
    getglobal(name .. "Low"):SetText("")
    getglobal(name .. "High"):SetText("")
    s:SetScript("OnValueChanged", function()
        if refreshing then return end
        -- Round it ourselves; the client hands back values like 0.85000002.
        local v = def.min + math.floor((this:GetValue() - def.min) / def.step + 0.5) * def.step
        v = math.floor(v * 100 + 0.5) / 100
        SliderText(def, v)
        if MBB.db[def.key] ~= v then
            MBB.db[def.key] = v
            MBB.Layout()
        end
    end)
    controls[def.key] = s
end

local function MakeCheck(name, parent, text, onClick)
    local c = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
    c:SetWidth(24)
    c:SetHeight(24)
    getglobal(name .. "Text"):SetText(text)
    c:SetScript("OnClick", onClick)
    return c
end

local function MakeArrow(row, up, x)
    local b = CreateFrame("Button", nil, row)
    b:SetWidth(20)
    b:SetHeight(20)
    b:SetPoint("RIGHT", row, "RIGHT", x, 0)
    local art = "Interface\\ChatFrame\\UI-ChatIcon-Scroll" .. (up and "Up" or "Down")
    b:SetNormalTexture(art .. "-Up")
    b:SetPushedTexture(art .. "-Down")
    b:SetDisabledTexture(art .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    b:SetScript("OnClick", function()
        MBB.Move(row.name, up and -1 or 1)
        MBB.RefreshOptions()
    end)
    return b
end

local function UpdateRows()
    local list = MBB.List()
    local total, inBox = getn(list), 0
    for i = 1, total do
        if list[i].place == "box" then inBox = inBox + 1 end
    end
    FauxScrollFrame_Update(MapButtonBarOptScroll, total, ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(MapButtonBarOptScroll)
    for i = 1, ROWS do
        local row, item = rows[i], list[i + offset]
        if item then
            row.name = item.name
            for p = 1, getn(PLACES) do
                local key = PLACES[p].key
                row[key]:SetChecked(item.place == key and 1 or nil)
            end
            row.label:SetText(MBB.Label(item.name) .. (item.shown and "" or " |cff888888(not showing)|r"))
            if item.place == "box" then
                row.up:Show()
                row.down:Show()
                if i + offset > 1 then row.up:Enable() else row.up:Disable() end
                if i + offset < inBox then row.down:Enable() else row.down:Disable() end
            else
                row.up:Hide()
                row.down:Hide()
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function Refresh()
    if not win or not win:IsShown() then return end
    refreshing = true
    for i = 1, getn(SLIDERS) do
        local def = SLIDERS[i]
        controls[def.key]:SetValue(MBB.db[def.key])
        SliderText(def, MBB.db[def.key])
    end
    controls.locked:SetChecked(MBB.db.locked and 1 or nil)
    controls.minimized:SetChecked(MBB.db.minimized and 1 or nil)
    refreshing = false
    UpdateRows()
end

local function Heading(text, x, y)
    local fs = win:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
    fs:SetText(text)
end

local function Build()
    win = CreateFrame("Frame", "MapButtonBarOptions", UIParent)
    win:Hide()
    win:SetWidth(460)
    win:SetHeight(460)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    win:SetFrameStrata("DIALOG")
    win:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function() this:StartMoving() end)
    win:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    table.insert(UISpecialFrames, "MapButtonBarOptions")   -- Escape closes it

    local title = win:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", win, "TOP", 0, -18)
    title:SetText("MapButtonBar")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() win:Hide() end)

    MakeSlider(SLIDERS[1], 26, -58)
    MakeSlider(SLIDERS[2], 244, -58)
    MakeSlider(SLIDERS[3], 26, -98)
    MakeSlider(SLIDERS[4], 244, -98)

    controls.locked = MakeCheck("MapButtonBarOptLocked", win, "Lock position", function()
        MBB.SetLocked(this:GetChecked())
    end)
    controls.locked:SetPoint("TOPLEFT", win, "TOPLEFT", 22, -124)
    controls.minimized = MakeCheck("MapButtonBarOptMinimized", win, "Minimized", function()
        MBB.SetMinimized(this:GetChecked())
    end)
    controls.minimized:SetPoint("TOPLEFT", win, "TOPLEFT", 142, -124)
    local reset = CreateFrame("Button", "MapButtonBarOptReset", win, "UIPanelButtonTemplate")
    reset:SetWidth(116)
    reset:SetHeight(22)
    reset:SetPoint("TOPRIGHT", win, "TOPRIGHT", -26, -125)
    reset:SetText("Reset position")
    reset:SetScript("OnClick", MBB.ResetPosition)

    Heading("Buttons", 26, -160)
    local hint = win:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", win, "TOPLEFT", 26, -177)
    hint:SetText("Choose where each one goes.")
    for p = 1, getn(PLACES) do
        local head = win:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        head:SetPoint("CENTER", win, "TOPLEFT", 22 + PLACES[p].x, -183)
        head:SetText(PLACES[p].text)
    end

    local scroll = CreateFrame("ScrollFrame", "MapButtonBarOptScroll", win, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", win, "TOPLEFT", 22, -198)
    scroll:SetWidth(386)
    scroll:SetHeight(ROWS * ROW_HEIGHT)
    scroll:SetScript("OnVerticalScroll", function()
        OnVerticalScroll(ROW_HEIGHT, UpdateRows)
    end)

    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, win)
        row:SetWidth(382)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", win, "TOPLEFT", 22, -198 - (i - 1) * ROW_HEIGHT)
        for p = 1, getn(PLACES) do
            local key = PLACES[p].key
            row[key] = MakeCheck("MapButtonBarOptRow" .. i .. key, row, "", function()
                MBB.SetPlace(row.name, key)
                UpdateRows()
            end)
            row[key]:SetPoint("CENTER", row, "LEFT", PLACES[p].x, 0)
        end
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.label:SetWidth(180)      -- long names must not run into the boxes
        row.label:SetHeight(ROW_HEIGHT)
        row.label:SetJustifyH("LEFT")
        row.up = MakeArrow(row, true, -22)
        row.down = MakeArrow(row, false, 0)
        rows[i] = row
    end
end

MBB.RefreshOptions = Refresh

function MBB.ToggleOptions()
    if not win then Build() end
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        Refresh()
    end
end
