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

local function login(saved)
    local ns = {}
    CraftCooldownAlertDB = saved
    assert(loadfile("CraftCooldownAlert.lua"))("CraftCooldownAlert", ns)
    driver:OnEvent("PLAYER_LOGIN")
    driver:OnEvent("PLAYER_ENTERING_WORLD")
    return ns
end

local ns = login()
local breadedDB = ns.DB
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
local remote
ns.ShowAlert = function(entries) remote = entries[1] end
ns.SetCharTracking("Player-Breaded", true)
ns.Evaluate()
assert(#messages == 1 and messages[1]:find("Mooncloth %(Its Breaded%)"))
assert(remote.remote and remote.entryKey == "mooncloth")
ns.SuppressEntry(remote)

-- The item and its use spell can report different cooldowns.
C_SkillInfo = { GetSkillLineInfoByID = function(id)
    if id == 165 then return { rank = 250 } end
end }
C_Item = { GetItemCount = function() return 1 end,
    GetItemSpell = function() return "Salt Shaker", 999 end }
local useCooldown = { isActive = true, startTime = now, duration = 3600 }
C_Spell.GetSpellCooldown = function(id)
    assert(id == 999)
    return useCooldown
end
C_Spell.GetItemCooldown = function()
    return { isActive = true, startTime = now, duration = 1.5 }
end
driver:OnEvent("SKILL_LINES_CHANGED")
local salt = ns.Entries[4]
assert(salt.deadline == time() + 3600 and #messages == 1)
C_Item.GetItemCooldown = function() return now, 1800 end
useCooldown = { isActive = false, startTime = 0, duration = 0 }
ns.Evaluate()
assert(salt.deadline == time() + 1800 and #messages == 1)
C_Item.GetItemCooldown = nil
C_Spell.GetItemCooldown = nil
now = now + 1800
useCooldown = nil
ns.Evaluate()
assert(ns.GetEntryStatus(salt, time()):find("On cooldown") and #messages == 1)
useCooldown = { isActive = false, startTime = 0, duration = 0 }
ns.Evaluate()
ns.Evaluate()
assert(salt.active == false and #messages == 2 and messages[2]:find("Salt Shaker"))

-- Dismissing another character's alert applies only to that cooldown cycle.
surname, known = "Breaded", { [18560] = true }
C_SkillInfo = nil
local moon = { isActive = false, startTime = 0, duration = 0 }
C_Spell.GetSpellCooldown = function(id) assert(id == 18560) return moon end
ns = login(breadedDB)
now = now + 4
ns.Evaluate()
assert(#messages == 2 and breadedDB.trackers.mooncloth.suppressed)
moon = { isActive = true, startTime = now, duration = 100 }
ns.Evaluate()
assert(not breadedDB.trackers.mooncloth.suppressed)
now = now + 101
moon.isActive = false
ns.Evaluate()
assert(#messages == 3 and messages[3]:find("Mooncloth"))
print("Tracking checks passed")
