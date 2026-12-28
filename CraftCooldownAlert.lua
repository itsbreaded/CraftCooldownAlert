local addonName, ns = ...

local ADDON_NAME = "CraftCooldownAlert"

-- Cooldowns shorter than this are the GCD or some other unrelated timer.
local MIN_REAL_COOLDOWN = 60
local POLL_INTERVAL = 1
local LOGIN_GRACE = 3

-- Cooldown start times are 32-bit millisecond counters. They wrap every
-- 2^32/1000 seconds (~49.7 days), so a cooldown started in an earlier client
-- session can compare as "in the future" to GetTime().
local COOLDOWN_WRAP = (2 ^ 32) / 1000

local ALCHEMY = 171
local TAILORING = 197
local LEATHERWORKING = 165

-- Every Forever profession recipe with a crafting cooldown. Durations are read
-- from the client, so Forever's shortened timers (1h/23h/47h/71h/95h) work.
-- `short = true` entries default to off so 1h/10m cooldowns do not spam.
local ENTRIES = {
    { key = "mooncloth", name = "Mooncloth", profession = "Tailoring", skillLine = TAILORING, requiredSkill = 230, spellID = 18560 },
    { key = "arcanite", name = "Transmute: Arcanite", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17187 },
    { key = "legionite", name = "Transmute: Legionite", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 1317279 },
    { key = "saltshaker", name = "Salt Shaker", profession = "Leatherworking", skillLine = LEATHERWORKING, requiredSkill = 250, itemID = 15846 },

    { key = "air_to_fire", name = "Transmute: Air to Fire", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17559 },
    { key = "fire_to_earth", name = "Transmute: Fire to Earth", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17560 },
    { key = "earth_to_water", name = "Transmute: Earth to Water", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17561 },
    { key = "water_to_air", name = "Transmute: Water to Air", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17562 },
    { key = "undeath_to_water", name = "Transmute: Undeath to Water", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17563 },
    { key = "water_to_undeath", name = "Transmute: Water to Undeath", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17564 },
    { key = "life_to_earth", name = "Transmute: Life to Earth", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17565 },
    { key = "earth_to_life", name = "Transmute: Earth to Life", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 275, spellID = 17566 },

    { key = "iron_to_gold", name = "Transmute: Iron to Gold", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 225, spellID = 11479, short = true },
    { key = "mithril_to_truesilver", name = "Transmute: Mithril to Truesilver", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 225, spellID = 11480, short = true },
    { key = "elemental_fire", name = "Transmute: Elemental Fire", profession = "Alchemy", skillLine = ALCHEMY, requiredSkill = 300, spellID = 25146, short = true },
}

ns.Entries = ENTRIES

local BY_SPELL = {}
local BY_KEY = {}
for _, entry in ipairs(ENTRIES) do
    BY_KEY[entry.key] = entry
    if entry.spellID then
        BY_SPELL[entry.spellID] = entry
    end
end

local db
local shared
local currentCharKey
local currentChar
local started = false
local worldReady = false
local loginAt = 0

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function CooldownRemaining(startTime, duration, nowUp)
    if startTime <= nowUp then
        return startTime + duration - nowUp
    end
    -- The stored start is one 32-bit wrap ahead (cooldown began before a
    -- client restart, or the counter wrapped during a long session).
    return startTime + duration - nowUp - COOLDOWN_WRAP
end

local function ParseCooldownInfo(info)
    if type(info) ~= "table" or IsSecret(info) then return nil end

    local active = info.isActive
    if IsSecret(active) or type(active) ~= "boolean" then return nil end

    local startTime, duration = info.startTime, info.duration
    if IsSecret(startTime) or IsSecret(duration)
        or type(startTime) ~= "number" or type(duration) ~= "number" then
        startTime, duration = nil, nil
    end

    return active, startTime, duration
end

local function ReadCooldown(entry)
    if entry.itemID then
        local spActive, spStart, spDuration
        if C_Spell and C_Spell.GetItemCooldown then
            local ok, info = pcall(C_Spell.GetItemCooldown, entry.itemID)
            if ok then
                spActive, spStart, spDuration = ParseCooldownInfo(info)
            end
        end

        local legacyActive, legacyStart, legacyDuration
        if C_Item and C_Item.GetItemCooldown then
            local ok, startTime, duration = pcall(C_Item.GetItemCooldown, entry.itemID)
            if ok and not IsSecret(startTime) and not IsSecret(duration)
                and type(startTime) == "number" and type(duration) == "number" then
                legacyActive = duration > 0 and startTime > 0
                legacyStart, legacyDuration = startTime, duration
            end
        end

        -- A global cooldown on one source can mask a real timer on another.
        if spActive and spDuration and spDuration >= MIN_REAL_COOLDOWN then
            return true, spStart, spDuration
        end
        if legacyActive and legacyDuration >= MIN_REAL_COOLDOWN then
            return true, legacyStart, legacyDuration
        end

        -- Some item cooldowns live on the item's use spell instead of the item.
        local spellActive, spellStart, spellDuration
        if C_Item and C_Item.GetItemSpell and C_Spell and C_Spell.GetSpellCooldown then
            local spellOk, _, spellID = pcall(C_Item.GetItemSpell, entry.itemID)
            if spellOk and type(spellID) == "number" and not IsSecret(spellID) then
                local cdOk, info = pcall(C_Spell.GetSpellCooldown, spellID)
                if cdOk then
                    spellActive, spellStart, spellDuration = ParseCooldownInfo(info)
                    if spellActive and (not spellDuration or spellDuration >= MIN_REAL_COOLDOWN) then
                        return true, spellStart, spellDuration
                    end
                end
            end
        end

        if spActive then return true, spStart, spDuration end
        if legacyActive then return true, legacyStart, legacyDuration end
        if spellActive ~= nil then return spellActive, spellStart, spellDuration end
        if spActive ~= nil then return spActive, spStart, spDuration end
        return legacyActive, legacyStart, legacyDuration
    end

    if not C_Spell or not C_Spell.GetSpellCooldown then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, entry.spellID)
    if not ok then return nil end
    return ParseCooldownInfo(info)
end

local function FormatRemaining(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    local days = math.floor(seconds / 86400)
    local hours = math.floor((seconds % 86400) / 3600)
    local minutes = math.floor((seconds % 3600) / 60)
    if days > 0 then return string.format("%dd %dh %dm", days, hours, minutes) end
    if hours > 0 then return string.format("%dh %dm", hours, minutes) end
    if minutes > 0 then return string.format("%dm", minutes) end
    return string.format("%ds", seconds)
end
ns.FormatRemaining = FormatRemaining

local function Notify(entries)
    if ns.ShowAlert then pcall(ns.ShowAlert, entries) end
    local names = {}
    for i, entry in ipairs(entries) do
        names[i] = entry.displayName or entry.name
    end
    local n = #names
    local text
    if n == 1 then
        text = names[1] .. " is ready."
    elseif n <= 4 then
        text = table.concat(names, ", ", 1, n - 1) .. " and " .. names[n] .. " are ready."
    else
        text = table.concat(names, ", ", 1, 3) .. string.format(" and %d more are ready.", n - 3)
    end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff2020Craft Cooldown Alert:|r " .. text)
    end
end

local function ReadSkillRank(skillLineID)
    if not C_SkillInfo or not C_SkillInfo.GetSkillLineInfoByID then return nil end
    local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, skillLineID)
    if not ok or type(info) ~= "table" or IsSecret(info) then return nil end
    local rank = info.rank
    if IsSecret(rank) or type(rank) ~= "number" then return nil end
    return rank
end
ns.GetSkillRank = ReadSkillRank

local function BuildKnownSpellSet()
    if not (C_TradeSkillUI and C_TradeSkillUI.GetAllProfessionTradeSkillLines
        and C_TradeSkillUI.GetProfessionInfoBySkillLineID
        and C_TradeSkillUI.GetProfessionSpells) then
        return nil
    end

    local ok, lines = pcall(C_TradeSkillUI.GetAllProfessionTradeSkillLines)
    if not ok or type(lines) ~= "table" then return nil end

    local known = {}
    local any = false
    for key, value in pairs(lines) do
        local skillLineID = type(value) == "number" and value or key
        if not IsSecret(skillLineID) and type(skillLineID) == "number" then
            local infoOk, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, skillLineID)
            if infoOk and type(info) == "table" and not IsSecret(info)
                and info.professionID ~= nil and not IsSecret(info.professionID) then
                local spellsOk, spells = pcall(C_TradeSkillUI.GetProfessionSpells, info.professionID, skillLineID)
                if spellsOk and type(spells) == "table" then
                    any = true
                    for spellKey, spellValue in pairs(spells) do
                        if not IsSecret(spellValue) and spellValue == true and not IsSecret(spellKey) and type(spellKey) == "number" then
                            known[spellKey] = true
                        end
                        if not IsSecret(spellValue) and type(spellValue) == "number" then
                            known[spellValue] = true
                        end
                    end
                end
            end
        end
    end

    return any and known or nil
end

local function ReadSpellKnown(spellID)
    if C_SpellBook then
        if C_SpellBook.IsSpellKnown then
            local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID, "Player")
            if ok and known == true then return true end
            if not ok then
                ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
                if ok and known == true then return true end
            end
        end
        if C_SpellBook.IsSpellKnownOrInSpellBook then
            local ok, known = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, spellID, "Player", true)
            if ok and known == true then return true end
        end
    end
    return false
end

local function ReadRecipeLearned(spellID)
    if not C_TradeSkillUI or not C_TradeSkillUI.GetRecipeInfo then return false end
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spellID)
    return ok and type(info) == "table" and not IsSecret(info) and info.learned == true
end

local function RefreshKnown()
    local knownSpells = BuildKnownSpellSet()
    local ranks = {}

    for _, entry in ipairs(ENTRIES) do
        local rank = ranks[entry.skillLine]
        if rank == nil then
            rank = ReadSkillRank(entry.skillLine) or false
            ranks[entry.skillLine] = rank
        end
        entry.rank = rank or nil

        if entry.itemID then
            entry.known = type(rank) == "number" and rank >= entry.requiredSkill
        else
            entry.known = (knownSpells and knownSpells[entry.spellID] == true)
                or ReadSpellKnown(entry.spellID)
                or ReadRecipeLearned(entry.spellID)
        end

        if not entry.icon then
            if entry.spellID and C_Spell and C_Spell.GetSpellTexture then
                local ok, texture = pcall(C_Spell.GetSpellTexture, entry.spellID)
                if ok and texture and not IsSecret(texture) then entry.icon = texture end
            elseif entry.itemID and C_Item and C_Item.GetItemIconByID then
                local ok, texture = pcall(C_Item.GetItemIconByID, entry.itemID)
                if ok and texture and not IsSecret(texture) then entry.icon = texture end
            end
        end
    end

    if ns.RefreshUI then ns.RefreshUI() end
end
ns.RefreshKnown = RefreshKnown

local function EnsureShared()
    CraftCooldownAlertShared = type(CraftCooldownAlertShared) == "table" and CraftCooldownAlertShared or {}
    shared = CraftCooldownAlertShared
    shared.chars = type(shared.chars) == "table" and shared.chars or {}
    ns.Shared = shared
end

local function EnsureCurrentChar()
    if not shared then EnsureShared() end
    -- Forever returns the surname separately, even when display names hide it.
    local first, surname = (UnitNameUnmodified or UnitName)("player")
    if not first or first == "" then return end
    local name = first
    if surname and surname ~= "" and not first:find(" ", 1, true) then
        name = first .. " " .. surname
    end
    local realm = GetRealmName and GetRealmName() or ""
    local _, classFile = UnitClass("player")
    local key = (UnitGUID and UnitGUID("player")) or (name .. "-" .. realm)
    local chars = shared.chars
    local char = chars[key]
    -- An alt can suppress this character's alert while its local DB is offline.
    -- Match the saved cycle before replacing the shared snapshot.
    if type(char) == "table" and type(char.cooldowns) == "table" then
        for _, entry in ipairs(ENTRIES) do
            local state = char.cooldowns[entry.key]
            if entry.deadline and type(state) == "table" and state.suppressed == true
                and tonumber(state.readyAt) == entry.deadline then
                entry.suppressed = true
                db.trackers[entry.key].suppressed = true
            end
        end
    end
    -- Old saves used only the first name and often had an empty realm.
    -- Inherit the checkbox, but rebuild timers from this character's own data.
    for _, old in ipairs({ name .. "-" .. realm, first .. "-" .. realm, first .. "-" }) do
        if old ~= key and type(chars[old]) == "table" then
            if type(char) ~= "table" then char = chars[old] end
            chars[old] = nil
        end
    end
    if type(char) ~= "table" then char = {} end
    chars[key] = char
    currentCharKey = key
    char.name = name
    char.realm = realm
    char.class = classFile or char.class
    char.tracking = char.tracking ~= false
    char.scanned = true
    char.cooldowns = {}
    char.lastSeen = time()
    currentChar = char
    ns.CurrentCharKey = key
end

function ns.GetCurrentCharKey()
    return currentCharKey
end

-- A zero deadline means already ready on this character. Only a positive
-- deadline can generate a new alert while playing another character.
local function PublishCooldown(entry)
    if not currentChar then return end
    local cds = currentChar.cooldowns
    if not entry.known or not entry.enabled or (entry.itemCount == 0 and not entry.active) then
        cds[entry.key] = nil
        return
    end
    local state = cds[entry.key] or {}
    cds[entry.key] = state
    state.known = true
    state.readyAt = entry.deadline or (entry.active == false and 0 or nil)
    state.alerted = entry.alerted
    state.suppressed = entry.suppressed
end

local function SetSuppressed(entry, suppressed)
    entry.suppressed = suppressed == true
    entry.alerted = false
    local state = db and db.trackers and db.trackers[entry.key]
    if state then
        state.suppressed = entry.suppressed
    end
end

function ns.SuppressEntry(entry)
    if entry.remote then
        local char = shared and shared.chars and shared.chars[entry.charKey]
        local state = char and type(char.cooldowns) == "table" and char.cooldowns[entry.entryKey]
        if type(state) == "table" then
            state.suppressed = true
            state.alerted = true
        end
        return
    end
    SetSuppressed(entry, true)
    PublishCooldown(entry)
end

local function ClearDeadline(entry)
    entry.deadline = nil
    local state = db and db.trackers and db.trackers[entry.key]
    if state then
        state.readyAt = nil
    end
end

local function AlertAllowed(entry, canAnnounce)
    if not canAnnounce or not entry.enabled or entry.suppressed or entry.alerted then
        return false
    end
    return entry.known and entry.itemCount ~= 0
end

local function CheckEntry(entry, nowEpoch, nowUp, canAnnounce)
    local active, startTime, duration = ReadCooldown(entry)
    if active == nil then
        entry.active = entry.deadline and true or nil
        return false
    end

    if duration then
        local remaining = CooldownRemaining(startTime, duration, nowUp)
        if active and duration >= MIN_REAL_COOLDOWN and remaining > 0 then
            -- A real cooldown is running: this starts a new readiness cycle,
            -- so any suppression from the previous cycle is cleared.
            entry.active = true
            entry.deadline = nowEpoch + remaining
            local state = db.trackers[entry.key]
            state.readyAt = entry.deadline
            SetSuppressed(entry, false)
            return false
        end

        if duration > 0 and duration < MIN_REAL_COOLDOWN then
            -- GCD: only treat it as ready if the tracked deadline is not ahead.
            if entry.deadline and nowEpoch < entry.deadline then
                return false
            end
        end
    else
        -- Secret cooldown values (combat). isActive stays readable.
        if active then
            entry.active = true
            return false
        end
    end

    -- No real cooldown is running.
    entry.active = false
    ClearDeadline(entry)

    if AlertAllowed(entry, canAnnounce) then
        entry.alerted = true
        return true
    end
    return false
end

local function MakeRemoteAlert(charKey, char, entry)
    local charName = char.name or charKey
    return {
        key = charKey .. ":" .. entry.key,
        charKey = charKey,
        entryKey = entry.key,
        remote = true,
        name = entry.name,
        displayName = entry.name .. " (" .. charName .. ")",
        active = false,
    }
end

local function EvaluateShared(nowEpoch, canAnnounce, ready)
    if not shared or not canAnnounce then return ready end
    for charKey, char in pairs(shared.chars) do
        if charKey ~= currentCharKey and type(char) == "table" and char.tracking ~= false then
            local cds = char.cooldowns
            if type(cds) == "table" then
                for entryKey, state in pairs(cds) do
                    local entry = BY_KEY[entryKey]
                    if entry and type(state) == "table" and state.known then
                        local readyAt = tonumber(state.readyAt)
                        if readyAt and readyAt > 0 and nowEpoch >= readyAt
                            and not state.alerted and not state.suppressed then
                            state.alerted = true
                            ready = ready or {}
                            ready[#ready + 1] = MakeRemoteAlert(charKey, char, entry)
                        end
                    end
                end
            end
        end
    end
    return ready
end

local function Evaluate()
    if not started or not db then return end

    local nowEpoch = time()
    local nowUp = GetTime()
    local canAnnounce = worldReady and nowUp >= loginAt + LOGIN_GRACE
    local ready

    for _, entry in ipairs(ENTRIES) do
        if entry.itemID and C_Item and C_Item.GetItemCount then
            local ok, count = pcall(C_Item.GetItemCount, entry.itemID, true)
            if ok and type(count) == "number" and not IsSecret(count) then
                entry.itemCount = count
            end
        end

        if entry.known and CheckEntry(entry, nowEpoch, nowUp, canAnnounce) then
            ready = ready or {}
            ready[#ready + 1] = entry
        end
        PublishCooldown(entry)
    end

    ready = EvaluateShared(nowEpoch, canAnnounce, ready)

    if ready then Notify(ready) end
    if ns.PruneAlert then pcall(ns.PruneAlert) end
end
ns.Evaluate = Evaluate

function ns.SetCharTracking(charKey, enabled)
    if not shared or type(shared.chars) ~= "table" then return end
    local char = shared.chars[charKey]
    if type(char) ~= "table" then return end
    char.tracking = enabled == true
    Evaluate()
    if ns.RefreshUI then ns.RefreshUI() end
end

local function GetEntryStatus(entry, now, ignoreAlerts)
    if not entry.known then
        return "|cff9d9d9dNot known|r"
    end
    if not ignoreAlerts and not entry.enabled then
        return "|cff9d9d9dOff|r"
    end
    if entry.itemID and entry.itemCount == 0 and not entry.active then
        return "|cff9d9d9dNo item|r"
    end
    if entry.active == nil then return "|cff9d9d9dChecking...|r" end
    if entry.active then
        if entry.deadline and entry.deadline > now then
            return "|cffffff00" .. FormatRemaining(entry.deadline - now) .. "|r"
        end
        return "|cffffff00On cooldown|r"
    end
    return "|cff40ff40Ready|r"
end
ns.GetEntryStatus = GetEntryStatus

local function ApplyEnabled(entry, enabled)
    entry.enabled = enabled == true
    if db then db.enabled[entry.key] = entry.enabled end
    entry.alerted = false
    if entry.enabled then
        SetSuppressed(entry, false)
    end
end

local function SetEnabled(entry, enabled)
    ApplyEnabled(entry, enabled)
    Evaluate()
    if ns.RefreshUI then ns.RefreshUI() end
end
ns.SetEnabled = SetEnabled

local function SetAllShown(enabled)
    if not db then return end
    for _, entry in ipairs(ENTRIES) do
        if (not db.onlyKnown) or entry.known then
            ApplyEnabled(entry, enabled)
        end
    end
    Evaluate()
    if ns.RefreshUI then ns.RefreshUI() end
end
ns.SetAllShown = SetAllShown

local function EnsureDB()
    CraftCooldownAlertDB = type(CraftCooldownAlertDB) == "table" and CraftCooldownAlertDB or {}
    db = CraftCooldownAlertDB
    if not shared then EnsureShared() end

    db.onlyKnown = db.onlyKnown ~= false
    db.enabled = type(db.enabled) == "table" and db.enabled or {}
    db.trackers = type(db.trackers) == "table" and db.trackers or {}
    db.ui = type(db.ui) == "table" and db.ui or {}
    db.ui.x = tonumber(db.ui.x) or 0
    db.ui.y = tonumber(db.ui.y) or 0

    -- First version stored Mooncloth and Arcanite at the root.
    if type(db.mooncloth) == "table" and type(db.trackers.mooncloth) ~= "table" then
        db.trackers.mooncloth = db.mooncloth
    end
    if type(db.arcanite) == "table" and type(db.trackers.arcanite) ~= "table" then
        db.trackers.arcanite = db.arcanite
    end
    db.mooncloth = nil
    db.arcanite = nil

    for _, entry in ipairs(ENTRIES) do
        if db.enabled[entry.key] == nil then
            db.enabled[entry.key] = not entry.short
        end
        entry.enabled = db.enabled[entry.key] ~= false

        local state = db.trackers[entry.key]
        if type(state) ~= "table" then
            state = {}
            db.trackers[entry.key] = state
        end
        entry.suppressed = state.suppressed == true
        entry.alerted = false
        local readyAt = tonumber(state.readyAt)
        entry.deadline = (readyAt and readyAt > 0) and readyAt or nil
        entry.active = entry.deadline and true or nil
        state.suppressed = entry.suppressed
        state.readyAt = entry.deadline
        state.pending = nil
    end

    ns.DB = db
end

local function PrintStatus(showAll)
    if not db then EnsureDB() end
    local now = time()
    local count = 0
    DEFAULT_CHAT_FRAME:AddMessage("|cffff2020Craft Cooldown Alert|r" .. (showAll and " (all)" or " (known)"))
    for _, entry in ipairs(ENTRIES) do
        if showAll or entry.known then
            count = count + 1
            DEFAULT_CHAT_FRAME:AddMessage("  " .. entry.name .. " - " .. GetEntryStatus(entry, now))
        end
    end
    if count == 0 then
        DEFAULT_CHAT_FRAME:AddMessage("  No known cooldowns. Use /cca to open the list.")
    end
end

SLASH_CRAFTCOOLDOWNALERT1 = "/cca"
SLASH_CRAFTCOOLDOWNALERT2 = "/craftcd"
SlashCmdList["CRAFTCOOLDOWNALERT"] = function(msg)
    local command = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
    if command == "test" or command == "flash" then
        if ns.TestAlert then pcall(ns.TestAlert) end
        DEFAULT_CHAT_FRAME:AddMessage("Craft Cooldown Alert: test flash.")
    elseif command == "status all" or command == "all" then
        PrintStatus(true)
    elseif command == "status" then
        PrintStatus(false)
    elseif command == "" or command == "toggle" then
        if ns.ToggleUI then
            ns.ToggleUI()
        else
            DEFAULT_CHAT_FRAME:AddMessage("Craft Cooldown Alert: UI not loaded.")
        end
    elseif command == "show" then
        if ns.ShowUI then
            ns.ShowUI()
        elseif ns.ToggleUI then
            ns.ToggleUI()
        end
    elseif command == "hide" then
        if ns.HideUI then ns.HideUI() end
    else
        DEFAULT_CHAT_FRAME:AddMessage("Craft Cooldown Alert: /cca (open), /cca test, /cca status [all]")
    end
end

local driver = CreateFrame("Frame")

-- Forever removed the old TRADE_SKILL_UPDATE event. Register defensively so one
-- unknown event can never abort the rest of the addon (that left the slash
-- command alive but no DB, no driver, and no UI).
local function Register(event)
    pcall(driver.RegisterEvent, driver, event)
end

Register("ADDON_LOADED")
Register("PLAYER_LOGIN")
Register("PLAYER_ENTERING_WORLD")
Register("PLAYER_LEAVING_WORLD")
Register("PLAYER_REGEN_ENABLED")
Register("SPELL_UPDATE_COOLDOWN")
Register("SPELLS_CHANGED")
Register("SKILL_LINES_CHANGED")
Register("TRADE_SKILL_LIST_UPDATE")
Register("BAG_UPDATE_DELAYED")
Register("PLAYER_LOGOUT")

driver:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == ADDON_NAME or addonName == nil then
            EnsureDB()
        end
    elseif event == "PLAYER_LOGIN" then
        if not db then EnsureDB() end
        if not shared then EnsureShared() end
        EnsureCurrentChar()
        started = true
        worldReady = false
        loginAt = GetTime()
        RefreshKnown()
        Evaluate()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if started then
            if not currentChar or not currentChar.name:find(" ", 1, true) then EnsureCurrentChar() end
            worldReady = true
            loginAt = GetTime()
            RefreshKnown()
            Evaluate()
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        worldReady = false
    elseif event == "PLAYER_REGEN_ENABLED" then
        if started then RefreshKnown() end
        Evaluate()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if not started then return end
        local spellID, baseSpellID = ...
        if IsSecret(spellID) or IsSecret(baseSpellID) then return end
        if spellID == nil or BY_SPELL[spellID] or BY_SPELL[baseSpellID] then
            Evaluate()
        end
    elseif event == "SPELLS_CHANGED" or event == "SKILL_LINES_CHANGED" then
        if started then
            RefreshKnown()
            Evaluate()
        end
    elseif event == "TRADE_SKILL_LIST_UPDATE" then
        if started then
            RefreshKnown()
            Evaluate()
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if started then
            Evaluate()
            if ns.RefreshUI then ns.RefreshUI() end
        end
    elseif event == "PLAYER_LOGOUT" then
        if currentChar then currentChar.lastSeen = time() end
        if db then
            for _, entry in ipairs(ENTRIES) do
                local state = db.trackers[entry.key]
                if state then
                    state.suppressed = entry.suppressed
                    state.readyAt = entry.deadline
                    state.pending = nil
                end
            end
        end
    end
end)

local pollElapsed = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    if not started then return end
    pollElapsed = pollElapsed + elapsed
    if pollElapsed < POLL_INTERVAL then return end
    pollElapsed = 0
    Evaluate()
end)
