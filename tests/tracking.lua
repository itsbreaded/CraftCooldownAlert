-- Run with Lua 5.1 from the addon directory.
local now, surname = 100, "Breaded"
local known = { [18560] = true, [17187] = true }
local messages = {}
local driver
function CreateFrame()
    driver = { RegisterEvent = function() end,
        SetScript = function(self, name, fn) self[name] = fn end }
    return driver
end

SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) table.insert(messages, text) end }
function UnitNameUnmodified() return "Its", surname end
function UnitGUID() return "Player-" .. surname end
function UnitClass() return "Mage", "MAGE" end
function time() return 1000 + now end
function GetTime() return now end
C_SpellBook = { IsSpellKnown = function(id) return known[id] end }
C_Spell = { GetSpellCooldown = function(id)
    assert(known[id], "polled unknown recipe")
    if id == 18560 and now < 200 then
        return { isActive = true, startTime = 100, duration = 100 }
    end
    return { isActive = false, startTime = 0, duration = 0 }
end }
CraftCooldownAlertShared = { chars = { ["Its-"] = { tracking = false } } }

local function login()
    local ns = {}
    CraftCooldownAlertDB = nil
    assert(loadfile("CraftCooldownAlert.lua"))("CraftCooldownAlert", ns)
    driver:OnEvent("PLAYER_LOGIN")
    driver:OnEvent("PLAYER_ENTERING_WORLD")
    return ns
end

local ns = login()
local chars = ns.Shared.chars
local char = chars[ns.CurrentCharKey]
assert(not chars["Its-"] and char.name == "Its Breaded" and char.class == "MAGE")
assert(not char.tracking and char.cooldowns.mooncloth.readyAt == 1200)
assert(char.cooldowns.arcanite.readyAt == 0 and not char.cooldowns.legionite)
ns.SetEnabled(ns.Entries[2], false)
assert(not char.cooldowns.arcanite)
ns.SetEnabled(ns.Entries[2], true)
known[17187] = nil
driver:OnEvent("SPELLS_CHANGED")
assert(not char.cooldowns.arcanite)
known[17187] = true
driver:OnEvent("SPELLS_CHANGED")
ns.SetCharTracking(ns.CurrentCharKey, true)
assert(char.cooldowns.mooncloth.readyAt == 1200)
surname, known = "Other", {}
ns = login()
assert(chars[ns.CurrentCharKey] ~= char and not next(chars[ns.CurrentCharKey].cooldowns))
ns.SetEnabled(ns.Entries[1], false)
now = 104
ns.Evaluate()
assert(#messages == 0)
ns.SetCharTracking("Player-Breaded", false)
now = 201
ns.Evaluate()
assert(#messages == 0 and char.cooldowns.mooncloth.readyAt == 1200)
ns.SetCharTracking("Player-Breaded", true)
ns.Evaluate()
assert(#messages == 1 and messages[1]:find("Mooncloth %(Its Breaded%)"))
print("Tracking checks passed")
