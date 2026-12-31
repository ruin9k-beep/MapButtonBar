-- MapButtonBar: compatibility layer for WoW Forever (the modern client).
-- The addon code is written for the 1.12 client. This file, listed only in
-- MapButtonBar_Mainline.toc, loads first and supplies what differs there. On
-- 1.12 MapButtonBarCompat is nil and the addon uses the game's own functions.

local C = {}
MapButtonBarCompat = C

function C.getn(t) return #t end
C.mod = math.fmod
function C.getglobal(name) return _G[name] end

-- 1.12 script handlers read this, event and arg1 instead of taking arguments.
local function Wrap(script, handler)
    if type(handler) ~= "function" then return handler end
    local isEvent = script == "OnEvent"
    return function(self, ...)
        local oldThis, oldEvent, oldArg1 = this, event, arg1
        this = self
        if isEvent then event, arg1 = ... else arg1 = ... end
        handler()
        this, event, arg1 = oldThis, oldEvent, oldArg1
    end
end

-- Only for the addon's own frames, never for a button it captures.
function C.CreateFrame(kind, name, parent, template)
    local f = CreateFrame(kind, name, parent, template or (kind == "Frame" and "BackdropTemplate") or nil)
    local setScript = f.SetScript
    f.SetScript = function(self, script, handler) setScript(self, script, Wrap(script, handler)) end
    if kind == "CheckButton" then
        local setChecked = f.SetChecked
        f.SetChecked = function(self, on) setChecked(self, on and true or false) end
    end
    return f
end

-- Called from the scroll frame's OnVerticalScroll.
function C.OnVerticalScroll(rowHeight, update)
    FauxScrollFrame_OnVerticalScroll(this, arg1, rowHeight, update)
end

-- Textures report the number of their file, not its path.
local RING = 136430      -- Interface\Minimap\MiniMap-TrackingBorder
function C.IsRing(texture) return texture == RING end

-- Frames an addon may not move. A protected button would also lock the whole
-- box in combat.
function C.Untouchable(f)
    if f:IsForbidden() or f:IsProtected() then return true end
    return issecretvalue ~= nil and issecretvalue(f:GetWidth()) or false
end

-- The mail icon has no name here, so it goes by the one it has on 1.12.
local MAIL = "MiniMapMailFrame"
local function MailFrame()
    local row = MinimapCluster and MinimapCluster.IndicatorFrame
    return row and row.MailFrame
end
function C.FindFrame(name)
    if name == MAIL then return MailFrame() end
    return _G[name]
end
function C.NameOf(f)
    if f == MailFrame() then return MAIL end
    return f:GetName()
end

-- The entry in the game's own addon menu by the minimap.
function MapButtonBar_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then
        MapButtonBar.ToggleOptions()
    else
        MapButtonBar.SetMinimized(not MapButtonBar.db.minimized)
    end
end
