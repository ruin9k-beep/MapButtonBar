-- MapButtonBar: gathers other addons' minimap buttons into one box.
-- Written for the 1.12 client, Lua 5.0: no "#", no "%" operator, no string
-- methods. WoW Forever runs it too, through CompatModern.lua.

MapButtonBar = {}        -- what Options.lua uses
local MBB = MapButtonBar

local C = MapButtonBarCompat or {}      -- filled in on WoW Forever only
local getn = C.getn or table.getn
local mod = C.mod or math.mod
local CreateFrame = C.CreateFrame or CreateFrame
local FindFrame = C.FindFrame or getglobal
local NameOf = C.NameOf or function(f) return f:GetName() end
local IsRing = C.IsRing or function(texture)
    return type(texture) == "string"
        and string.find(string.lower(texture), "minimap%-trackingborder") ~= nil
end
local Untouchable = C.Untouchable or function() return false end

local BUTTON = 32        -- buttons are 29 to 33 wide; db.spacing goes between
local PAD = 10           -- box edge, also the part you drag
local DEFAULTS = { columns = 6, spacing = 4, scale = 1, opacity = 0.7 }
MBB.MAX_COLUMNS = 20
local MIN_SIZE, MAX_SIZE = 20, 48   -- smaller is a map pin, larger is a panel

-- The game's own frames that are part of the minimap itself. They stay.
local STOCK = {
    MinimapBackdrop = true, MinimapCluster = true, Minimap = true,
    MinimapZoomIn = true, MinimapZoomOut = true, MinimapToggleButton = true,
    MinimapZoneTextButton = true, MiniMapPing = true, MinimapPing = true,
    MiniMapTrackingFrame = true, MiniMapMeetingStoneFrame = true,
    GameTimeFrame = true,
    -- WoW Forever
    TimeManagerClockButton = true, AddonCompartmentFrame = true,
    ExpansionLandingPageMinimapButton = true, HybridMinimap = true,
}

-- The game's own buttons that do belong in the box. Taken by name, because
-- some are plain icons that nothing else would tell from decoration.
local GAME = {
    MiniMapMailFrame = "Unread mail",
    MinimapShopFrame = "Donation shop",
    LFTMinimapButton = "Group finder",
    TWMiniMapBattlefieldFrame = "Battleground finder",
    MiniMapBattlefieldFrame = "Battleground queue",
    EBC_Minimap = "Radio",
}

-- Map pins that could pass for buttons, by the start of their name.
local PINS = {
    "pfMiniMapPin", "GatherNote", "GatherMatePin", "FishingExtravaganzaMini",
    "MiniNotePOI", "FWGMinimapPOI", "QuestieNote", "CartographerNotes",
    "QuestieFrame", "HandyNotes",
}

-- Buttons whose name says nothing about the minimap.
local EXTRA = { TmogButton = true }

local bar = CreateFrame("Frame", "MapButtonBarFrame", UIParent)
-- The small button that opens and closes the box. The box hangs off it.
local toggle = CreateFrame("Button", "MapButtonBarToggle", UIParent)
local gear = CreateFrame("Button", "MapButtonBarGear", bar)   -- opens the options
-- Buttons you hide live in here. It never shows, so neither do they, even
-- when their addon calls Show.
local closet = CreateFrame("Frame", "MapButtonBarCloset", UIParent)
closet:Hide()
local db                 -- the saved settings

local function UseSettings(saved)
    db = saved
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.skip = db.skip or {}      -- name -> true: left on the minimap
    db.hidden = db.hidden or {}  -- name -> true: shown nowhere
    db.order = db.order or {}    -- names, in display order
    MBB.db = db
end
UseSettings({})
local captured = {}      -- list of records, in display order
local byFrame = {}       -- frame -> record
local released = false   -- /mapbar release: hands off until /mapbar scan

local function Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffMapButtonBar:|r " .. text)
end

----------------------------------------------------------------------
-- Telling a button from everything else on the minimap
----------------------------------------------------------------------

local function IsFrame(o)
    return type(o) == "table" and type(rawget(o, 0)) == "userdata"
        and type(o.GetObjectType) == "function"
end

local function IsClickable(f)
    local kind = f:GetObjectType()
    if kind ~= "Button" and kind ~= "CheckButton" then return false end
    return (f:GetScript("OnClick") or f:GetScript("OnMouseUp")
        or f:GetScript("OnMouseDown")) and true or false
end

-- The round gold border nearly every minimap button wears.
local function HasRing(f)
    local regions = { f:GetRegions() }
    for i = 1, getn(regions) do
        local r = regions[i]
        if r:GetObjectType() == "Texture" and IsRing(r:GetTexture()) then return true end
    end
    return false
end

-- Asks the question of the frame, then of its direct children: many addons
-- put the real button inside a plain holder frame and move the holder.
local function SelfOrChild(f, test)
    if test(f) then return true end
    local children = { f:GetChildren() }
    for i = 1, getn(children) do
        if test(children[i]) then return true end
    end
    return false
end

local function IsPin(name)
    for i = 1, getn(PINS) do
        if string.find(name, PINS[i], 1, true) == 1 then return true end
    end
    return false
end

local function LooksLikeButton(f)
    if f == bar or f == toggle or byFrame[f] or Untouchable(f) then return false end
    local name = NameOf(f)
    if name and (STOCK[name] or GAME[name] or IsPin(name)) then return false end
    local w, h = f:GetWidth(), f:GetHeight()
    if w < MIN_SIZE or w > MAX_SIZE or h < MIN_SIZE or h > MAX_SIZE then return false end
    if not SelfOrChild(f, IsClickable) then return false end
    -- Without a name, only the gold ring tells a button from a map pin.
    return name ~= nil or SelfOrChild(f, HasRing)
end

-- Some addons hang their button on the screen instead of the minimap.
local function LooksLikeLooseButton(name, f)
    if EXTRA[name] then return LooksLikeButton(f) end
    local lower = string.lower(name)
    if not string.find(lower, "minimap", 1, true) then return false end
    if not (string.find(lower, "button$") or string.find(lower, "icon$")
        or string.find(lower, "frame$")) then return false end
    local parent = f:GetParent()
    if parent and parent ~= UIParent then return false end
    return LooksLikeButton(f) and SelfOrChild(f, HasRing)
end

----------------------------------------------------------------------
-- Capture and release
----------------------------------------------------------------------

-- Addons keep calling these on their button. While it is ours they do nothing.
local BLOCKED = {
    "SetPoint", "ClearAllPoints", "SetAllPoints", "SetParent",
    "SetFrameStrata", "SetFrameLevel", "StartMoving", "StopMovingOrSizing",
    "IsVisible",
}
local DRAG = { "OnDragStart", "OnDragStop" }
local function Nothing() end
-- WoW Forever's mail icon tells its parent to arrange itself.
bar.Layout, closet.Layout = Nothing, Nothing

local function EachDescendant(f, fn)
    local children = { f:GetChildren() }
    for i = 1, getn(children) do
        fn(children[i])
        EachDescendant(children[i], fn)
    end
end

-- Moves a frame to a level and keeps its children the same distance above it.
local function SetLevels(rec, level)
    rec.call.SetFrameLevel(rec.frame, level)
    for child, above in pairs(rec.above) do
        child:SetFrameLevel(math.max(0, level + above))
    end
end

local function MoveTo(rec, host)
    if rec.host == host then return end
    rec.host = host
    rec.call.SetParent(rec.frame, host)
    rec.call.SetFrameStrata(rec.frame, bar:GetFrameStrata())
    SetLevels(rec, bar:GetFrameLevel() + 5)
end

local function Capture(f)
    local rec = {
        frame = f, name = NameOf(f) or "(unnamed)",
        parent = f:GetParent(), strata = f:GetFrameStrata(), level = f:GetFrameLevel(),
        call = {}, own = {}, above = {}, drags = {}, points = {},
    }
    for i = 1, getn(BLOCKED) do
        local m = BLOCKED[i]
        rec.own[m] = rawget(f, m)    -- usually nil; some addons wrap methods
        rec.call[m] = f[m]
    end

    local point, rel, relPoint, x, y = f:GetPoint()
    if point then rec.points[1] = { point, rel or rec.parent or UIParent, relPoint, x, y } end

    -- Dragging would only scramble the addon's saved minimap position.
    local function TakeDrags(frame)
        for i = 1, getn(DRAG) do
            local handler = frame:GetScript(DRAG[i])
            if handler then
                table.insert(rec.drags, { frame, DRAG[i], handler })
                frame:SetScript(DRAG[i], nil)
            end
        end
    end
    TakeDrags(f)
    EachDescendant(f, function(child)
        rec.above[child] = child:GetFrameLevel() - rec.level
        TakeDrags(child)
    end)

    MoveTo(rec, db.hidden[rec.name] and closet or bar)

    for i = 1, getn(BLOCKED) do f[BLOCKED[i]] = Nothing end
    -- Addons ask IsVisible to learn if their button is turned on. A closed box
    -- would make that a wrong "no".
    f.IsVisible = function() return f:IsShown() end
    -- Remember where the addon wants its button, for when we give it back.
    f.ClearAllPoints = function() rec.points = {} end
    f.SetPoint = function(_, a, b, c, d, e)
        for i = getn(rec.points), 1, -1 do
            if rec.points[i][1] == a then table.remove(rec.points, i) end
        end
        table.insert(rec.points, { a, b, c, d, e })
    end

    byFrame[f] = rec
    table.insert(captured, rec)
end

local function Release(rec)
    local f = rec.frame
    for i = 1, getn(BLOCKED) do f[BLOCKED[i]] = rec.own[BLOCKED[i]] end
    f:SetParent(rec.parent or UIParent)
    f:SetFrameStrata(rec.strata)
    SetLevels(rec, rec.level)
    f:ClearAllPoints()
    for i = 1, getn(rec.points) do
        local p = rec.points[i]
        if type(p[2]) == "number" then           -- SetPoint(point, x, y)
            f:SetPoint(p[1], p[2], p[3])
        elseif p[2] == nil then                  -- SetPoint(point)
            f:SetPoint(p[1])
        else
            f:SetPoint(p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0)
        end
    end
    if getn(rec.points) == 0 then f:SetPoint("CENTER", Minimap, "CENTER", 0, -80) end
    for i = 1, getn(rec.drags) do
        local d = rec.drags[i]
        d[1]:SetScript(d[2], d[3])
    end
    byFrame[f] = nil
end

----------------------------------------------------------------------
-- The box
----------------------------------------------------------------------

-- Opens the box toward the middle of the screen, so it never runs off the edge.
local function PlaceBar()
    local x, y = toggle:GetCenter()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local side, other, gap = "LEFT", "RIGHT", 2
    if x and x > w / 2 then side, other, gap = "RIGHT", "LEFT", -2 end
    local edge = "TOP"
    if y and y < h / 2 then edge = "BOTTOM" end
    bar:ClearAllPoints()
    bar:SetPoint(edge .. side, toggle, edge .. other, gap, 0)
end

local function PlaceToggle()
    toggle:ClearAllPoints()
    if db.x and db.y then
        toggle:SetPoint("CENTER", UIParent, "BOTTOMLEFT", db.x, db.y)
    else
        toggle:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end
    PlaceBar()
end

local moving, movedAt = false, nil

local function StartDrag()
    if db.locked then return end
    moving = true
    GameTooltip:Hide()
    toggle:StartMoving()
end

local function StopDrag()
    if not moving then return end
    moving = false
    movedAt = GetTime()
    toggle:StopMovingOrSizing()
    -- We save the position ourselves; the client's own copy would fight it.
    if toggle.SetUserPlaced then toggle:SetUserPlaced(false) end
    local x, y = toggle:GetCenter()
    if x and y then db.x, db.y = x, y end
    PlaceToggle()
end

toggle:SetFrameStrata("MEDIUM")
toggle:SetFrameLevel(8)
toggle:SetMovable(true)
toggle:SetClampedToScreen(true)
toggle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
toggle:RegisterForDrag("LeftButton")
toggle:SetScript("OnDragStart", StartDrag)
toggle:SetScript("OnDragStop", StopDrag)
toggle:Hide()

-- Gives a button the usual round minimap look.
local function Dress(button, texture)
    button:SetWidth(BUTTON)
    button:SetHeight(BUTTON)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(texture)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetWidth(20)
    icon:SetHeight(20)
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -6)
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetWidth(53)
    ring:SetHeight(53)
    ring:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
end
Dress(toggle, "Interface\\Icons\\INV_Misc_Bag_08")
Dress(gear, "Interface\\Icons\\INV_Misc_Gear_01")
gear:RegisterForClicks("LeftButtonUp")
gear:SetScript("OnClick", function() MBB.ToggleOptions() end)
gear:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT")
    GameTooltip:SetText("MapButtonBar options")
    GameTooltip:Show()
end)
gear:SetScript("OnLeave", function() GameTooltip:Hide() end)

bar:SetFrameStrata("MEDIUM")
bar:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar:SetScript("OnDragStart", StartDrag)
bar:SetScript("OnDragStop", StopDrag)
bar:Hide()
PlaceToggle()

local function PlaceInCell(index, setPoint, frame)
    local cell = BUTTON + db.spacing
    local col = mod(index, db.columns)
    local row = math.floor(index / db.columns)
    setPoint(frame, "CENTER", bar, "TOPLEFT",
        PAD + cell * col + BUTTON / 2, -(PAD + cell * row + BUTTON / 2))
end

-- Hidden buttons take no space: addons hide theirs when you turn them off,
-- and the mail icon only shows while there is unread mail.
local function Layout()
    if released then
        bar:Hide()
        toggle:Hide()
        return
    end
    local count = 0
    for i = 1, getn(captured) do
        local rec = captured[i]
        rec.shown = rec.frame:IsShown()
        MoveTo(rec, db.hidden[rec.name] and closet or bar)
        if rec.shown and rec.host == bar then
            rec.call.ClearAllPoints(rec.frame)
            PlaceInCell(count, rec.call.SetPoint, rec.frame)
            count = count + 1
        end
    end
    gear:ClearAllPoints()        -- always the last one in the box
    PlaceInCell(count, gear.SetPoint, gear)
    count = count + 1

    local columns, rows = math.min(count, db.columns), math.ceil(count / db.columns)
    bar:SetWidth(2 * PAD + BUTTON * columns + db.spacing * (columns - 1))
    bar:SetHeight(2 * PAD + BUTTON * rows + db.spacing * (rows - 1))
    bar:SetScale(db.scale)
    bar:SetBackdropColor(0, 0, 0, db.opacity)
    bar:SetBackdropBorderColor(1, 1, 1, db.opacity)
    toggle:Show()
    if db.minimized then bar:Hide() else bar:Show() end
end

local function SetMinimized(minimized)
    db.minimized = minimized and true or false
    Layout()
    MBB.RefreshOptions()
end

local function SetLocked(locked)
    db.locked = locked and true or false
    Say(db.locked and "Locked in place." or "Unlocked. Drag the round button or the edge of the box.")
    MBB.RefreshOptions()
end

local function ShowTip()
    GameTooltip:SetOwner(toggle, "ANCHOR_LEFT")
    GameTooltip:SetText("MapButtonBar")
    GameTooltip:AddLine("Left-click: " .. (db.minimized and "open the box" or "minimize the box"), 1, 1, 1)
    GameTooltip:AddLine("Right-click: options", 1, 1, 1)
    if not db.locked then GameTooltip:AddLine("Drag: move", 0.7, 0.7, 0.7) end
    GameTooltip:Show()
end

toggle:SetScript("OnClick", function()
    -- Ignore the click that can follow the end of a drag.
    if movedAt and GetTime() - movedAt < 0.3 then return end
    if arg1 == "RightButton" then MBB.ToggleOptions() else SetMinimized(not db.minimized) end
    ShowTip()
end)
toggle:SetScript("OnEnter", ShowTip)
toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function ShownChanged()
    for i = 1, getn(captured) do
        if captured[i].frame:IsShown() ~= captured[i].shown then return true end
    end
    return false
end

----------------------------------------------------------------------
-- Scanning
----------------------------------------------------------------------

-- A readable name for the options and the chat list.
local ENDINGS = { "Frame$", "Button$", "_?Icon$", "_?Mini[Mm]ap$", "_$" }
local function Label(name)
    if GAME[name] then return GAME[name] end
    local label = string.gsub(name, "^LibDBIcon10_", "")
    for pass = 1, 2 do
        for i = 1, getn(ENDINGS) do label = string.gsub(label, ENDINGS[i], "") end
    end
    if label == "" then return name end
    return label
end
MBB.Label = Label

-- Buttons not placed by hand yet go to the end, by name.
local function Sort()
    local place = {}
    for i = 1, getn(db.order) do place[db.order[i]] = i end
    table.sort(captured, function(a, b)
        local pa, pb = place[a.name] or 10000, place[b.name] or 10000
        if pa ~= pb then return pa < pb end
        return string.lower(Label(a.name)) < string.lower(Label(b.name))
    end)
end

local function ScanChildren(parent, found)
    if not parent then return end
    local children = { parent:GetChildren() }
    for i = 1, getn(children) do
        if LooksLikeButton(children[i]) then found[children[i]] = true end
    end
end

-- full also walks every global, for buttons that are not on the minimap.
local function Scan(full)
    if released then return 0 end
    local found = {}
    ScanChildren(Minimap, found)
    ScanChildren(MinimapCluster, found)
    ScanChildren(MinimapBackdrop, found)
    if full then
        for name, o in pairs(getfenv(0)) do
            if type(name) == "string" and IsFrame(o) and LooksLikeLooseButton(name, o) then
                found[o] = true
            end
        end
    end
    for name in pairs(GAME) do
        local f = FindFrame(name)
        if IsFrame(f) and not byFrame[f] and not Untouchable(f) then found[f] = true end
    end
    local new = 0
    for f in pairs(found) do
        if not db.skip[NameOf(f) or ""] then
            Capture(f)
            new = new + 1
        end
    end
    if new > 0 then
        Sort()
        Layout()
        MBB.RefreshOptions()
    end
    return new
end

----------------------------------------------------------------------
-- For the options window
----------------------------------------------------------------------

MBB.Layout = Layout
MBB.SetMinimized = SetMinimized
MBB.SetLocked = SetLocked
function MBB.RefreshOptions() end    -- Options.lua fills these in
function MBB.ToggleOptions() end

function MBB.ResetPosition()
    db.x, db.y = nil, nil
    PlaceToggle()
end

-- Every named button we know: the ones in the box in order, then the ones
-- left on the minimap, then the hidden ones.
function MBB.List()
    local list, left, hidden = {}, {}, {}
    for i = 1, getn(captured) do
        local rec = captured[i]
        if NameOf(rec.frame) then
            local isHidden = db.hidden[rec.name]
            table.insert(isHidden and hidden or list, { name = rec.name,
                place = isHidden and "hidden" or "box", shown = rec.frame:IsShown() })
        end
    end
    for name in pairs(db.skip) do
        local f = FindFrame(name)
        if IsFrame(f) then table.insert(left, { name = name, place = "map", shown = f:IsShown() }) end
    end
    local function ByLabel(a, b) return string.lower(Label(a.name)) < string.lower(Label(b.name)) end
    table.sort(left, ByLabel)
    table.sort(hidden, ByLabel)
    for i = 1, getn(left) do table.insert(list, left[i]) end
    for i = 1, getn(hidden) do table.insert(list, hidden[i]) end
    return list
end

-- place is "box", "map" or "hidden".
function MBB.SetPlace(name, place)
    db.hidden[name] = place == "hidden" and true or nil
    if place ~= "map" then
        db.skip[name] = nil
        Scan(true)       -- picks it up if it was on the minimap
        Layout()
        return
    end
    db.skip[name] = true
    for i = getn(captured), 1, -1 do
        if captured[i].name == name then
            Release(captured[i])
            table.remove(captured, i)
        end
    end
    Layout()
end

-- Swaps a button with its neighbour in the box; by is -1 or 1.
function MBB.Move(name, by)
    local known = {}
    for i = 1, getn(db.order) do known[db.order[i]] = true end
    local names = {}
    for i = 1, getn(captured) do
        local rec = captured[i]
        if NameOf(rec.frame) then
            if not db.hidden[rec.name] then table.insert(names, rec.name) end
            if not known[rec.name] then table.insert(db.order, rec.name) end
        end
    end
    local other
    for i = 1, getn(names) do
        if names[i] == name then other = names[i + by] end
    end
    if not other then return end
    for i = 1, getn(db.order) do
        if db.order[i] == name then
            db.order[i] = other
        elseif db.order[i] == other then
            db.order[i] = name
        end
    end
    Sort()
    Layout()
end

-- The bar can be hidden, and hidden frames get no OnUpdate, so a separate
-- frame does the timing.
local driver = CreateFrame("Frame", "MapButtonBarDriver")
local scans = {}         -- times of the full scans still to come
local nextLook, nextQuick = 0, 0
local entered = false

local function ScanSoon()
    local now = GetTime()
    scans = { now + 0.5, now + 3, now + 10 }
end

driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function()
    if event == "ADDON_LOADED" and arg1 == "MapButtonBar" then
        if type(MapButtonBarDB) ~= "table" then MapButtonBarDB = {} end
        UseSettings(MapButtonBarDB)
        PlaceToggle()
    elseif event == "PLAYER_ENTERING_WORLD" and not entered then
        entered = true
        PlaceToggle()    -- again, now that the screen size is final
        Layout()
        ScanSoon()
    elseif event == "ADDON_LOADED" and entered then
        ScanSoon()       -- an addon that loads on demand
    end
end)
driver:SetScript("OnUpdate", function()
    local now = GetTime()
    if not entered or now < nextLook then return end
    nextLook = now + 0.25
    if scans[1] and now >= scans[1] then
        table.remove(scans, 1)
        Scan(true)
    elseif now >= nextQuick then
        nextQuick = now + 5
        Scan(false)
    end
    if ShownChanged() then Layout() end
end)

----------------------------------------------------------------------
-- /mapbar
----------------------------------------------------------------------

SLASH_MAPBUTTONBAR1 = "/mapbar"
SlashCmdList["MAPBUTTONBAR"] = function(msg)
    msg = string.lower(msg or "")
    local _, _, columns = string.find(msg, "^columns%s+(%d+)$")
    columns = tonumber(columns or "")
    if msg == "toggle" then
        SetMinimized(not db.minimized)
    elseif msg == "lock" then
        SetLocked(not db.locked)
    elseif columns then
        db.columns = math.max(1, math.min(columns, MBB.MAX_COLUMNS))
        Layout()
        MBB.RefreshOptions()
        Say(db.columns .. " per row.")
    elseif msg == "reset" then
        MBB.ResetPosition()
    elseif msg == "list" then
        Say(getn(captured) .. " captured:")
        for i = 1, getn(captured) do
            Say("  " .. Label(captured[i].name) .. " - " .. captured[i].name .. (db.hidden[captured[i].name] and " (hidden by you)"
                or captured[i].frame:IsShown() and "" or " (not showing right now)"))
        end
    elseif msg == "release" then
        for i = 1, getn(captured) do Release(captured[i]) end
        captured = {}
        released = true
        Layout()
        Say("Buttons are back on the minimap. Type /mapbar scan to collect them again.")
    elseif msg == "scan" then
        released = false
        Say(Scan(true) .. " new, " .. getn(captured) .. " in total.")
    elseif msg == "options" then
        MBB.ToggleOptions()
    else
        Say("/mapbar options: open the options")
        Say("/mapbar toggle: open or minimize the box")
        Say("/mapbar lock: lock or unlock its position")
        Say("/mapbar columns 6: buttons per row, 1 to " .. MBB.MAX_COLUMNS)
        Say("/mapbar reset: back to the middle of the screen")
        Say("/mapbar list, /mapbar scan, /mapbar release")
    end
end
