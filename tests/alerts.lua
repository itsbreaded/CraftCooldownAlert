-- Run with Lua 5.1 from the addon directory.
UISpecialFrames = {}
local frames = {}
local methods = {}
function methods:SetScript(event, fn) self.scripts[event] = fn end
function methods:Show() self.shown = true end
function methods:IsShown() return self.shown end
function methods:Hide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:CreateFontString() return CreateFrame() end
function methods:CreateTexture() return CreateFrame() end
function CreateFrame(_, name)
    local frame = setmetatable({ scripts = {}, shown = true }, {
        __index = function(_, key) return methods[key] or function() end end,
    })
    if name then frames[name] = frame end
    return frame
end

local alt = {}
local ns = { Shared = { chars = { alt = alt } } }
assert(loadfile("CraftCooldownAlert_UI.lua"))("CraftCooldownAlert", ns)
ns.ShowAlert({ { key = "alt:mooncloth", remote = true, charKey = "alt", name = "Mooncloth" } })
local popup, flash = frames.CraftCooldownAlertPopup, frames.CraftCooldownAlertFlash
ns.PruneAlert()
assert(popup:IsShown() and flash:IsShown())
alt.tracking = false
ns.PruneAlert()
assert(not popup:IsShown() and not flash:IsShown())

local salt = { key = "saltshaker", name = "Salt Shaker", known = true,
    enabled = true, active = false, itemCount = 1 }
ns.ShowAlert({ salt })
ns.PruneAlert()
assert(popup:IsShown())
salt.itemCount = 0
ns.PruneAlert()
assert(not popup:IsShown() and not flash:IsShown())
print("Alert checks passed")
