local addonName, ns = ...

local ROW_HEIGHT = 54
local CHAR_ROW_HEIGHT = 48
local WIDTH, HEIGHT = 540, 560
local FALLBACK_ICON = 134400

local FLASH_SECONDS = 2.4
local FLASH_PULSES = 4
local FLASH_ALPHA = 0.35

local frame
local scroll
local content
local onlyKnownCheck
local emptyText
local popup
local flash
local alertEntries = {}
local alertSeen = {}
local rows = {}

local tab = "cooldowns"
local cooldownControls = {}
local tabButtons = {}
local charScroll
local charContent
local charHint
local charEmpty
local charRows = {}

local function Click()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

local function SavePosition()
    local db = ns.DB
    if not db or not frame then return end
    local fx, fy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if fx and fy and ux and uy then
        db.ui.x = (fx - ux)
        db.ui.y = (fy - uy)
    end
end

local function EnsureFlash()
    if flash then return flash end

    flash = CreateFrame("Frame", "CraftCooldownAlertFlash", UIParent)
    flash:SetAllPoints(UIParent)
    flash:SetFrameStrata("FULLSCREEN")
    flash:EnableMouse(false)
    flash:Hide()

    local texture = flash:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(flash)
    texture:SetColorTexture(1, 0.03, 0.03, 1)
    texture:SetAlpha(0)
    flash.texture = texture

    flash:SetScript("OnUpdate", function(self, elapsed)
        if not self.active then return end
        self.elapsed = (self.elapsed or 0) + elapsed
        local phase = self.elapsed % FLASH_SECONDS
        local wave = 0.5 - 0.5 * math.cos((2 * math.pi * FLASH_PULSES) * (phase / FLASH_SECONDS))
        texture:SetAlpha(FLASH_ALPHA * wave)
    end)

    return flash
end

local function StartFlash()
    local f = EnsureFlash()
    f.active = true
    f.elapsed = 0
    f.texture:SetAlpha(0)
    f:Show()
end

local function StopFlash()
    if not flash then return end
    flash.active = false
    flash.elapsed = nil
    flash.texture:SetAlpha(0)
    flash:Hide()
end

local function AlertText()
    local names = {}
    for i, entry in ipairs(alertEntries) do
        names[i] = entry.displayName or entry.name
    end
    local n = #names
    if n == 0 then return "" end
    if n == 1 then return names[1] .. " is ready." end
    if n <= 4 then
        return table.concat(names, ", ", 1, n - 1) .. " and " .. names[n] .. " are ready."
    end
    return table.concat(names, ", ", 1, 3) .. string.format(" and %d more are ready.", n - 3)
end

local function MarkSuppressed()
    for _, entry in ipairs(alertEntries) do
        -- If it started a new cooldown while the popup was up, leave it alone.
        if not entry.active and ns.SuppressEntry then
            ns.SuppressEntry(entry)
        end
    end
    alertEntries = {}
    alertSeen = {}
end

local function EnsurePopup()
    if popup then return popup end

    popup = CreateFrame("Frame", "CraftCooldownAlertPopup", UIParent, "BackdropTemplate")
    popup:SetSize(400, 200)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:SetPoint("TOP", UIParent, "TOP", 0, -120)
    popup:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    popup:SetBackdropColor(0.08, 0.02, 0.02, 0.97)
    popup:SetBackdropBorderColor(0.9, 0.2, 0.2, 1)
    popup:Hide()

    local title = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("Cooldown Ready")
    title:SetTextColor(1, 0.35, 0.35)

    popup.message = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    popup.message:SetPoint("TOP", 0, -46)
    popup.message:SetWidth(360)
    popup.message:SetJustifyH("CENTER")
    popup.message:SetText("")

    local hint = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", 0, 46)
    hint:SetText("|cff9d9d9dThe screen flashes until you suppress it.|r")

    local buttons = CreateFrame("Frame", nil, popup)
    buttons:SetSize(208, 24)
    buttons:SetPoint("BOTTOM", 0, 14)

    local suppress = CreateFrame("Button", nil, buttons, "UIPanelButtonTemplate")
    suppress:SetSize(110, 24)
    suppress:SetPoint("LEFT")
    suppress:SetText("Suppress")
    suppress:SetScript("OnClick", function() ns.SuppressAlert() end)

    local manage = CreateFrame("Button", nil, buttons, "UIPanelButtonTemplate")
    manage:SetSize(90, 24)
    manage:SetPoint("LEFT", suppress, "RIGHT", 8, 0)
    manage:SetText("Manage")
    manage:SetScript("OnClick", function()
        ns.ShowUI()
        ns.ShowTab(alertEntries[1] and alertEntries[1].remote and "characters" or "cooldowns")
    end)

    popup:SetScript("OnHide", function()
        MarkSuppressed()
        StopFlash()
    end)

    table.insert(UISpecialFrames, "CraftCooldownAlertPopup")
    return popup
end

local function InCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    return false
end

local function ShowAlert(entries)
    if type(entries) ~= "table" or #entries == 0 then return end

    -- Cooldown tracking still detects and announces the readiness; only the
    -- screen flash and suppress/manage popup are skipped during combat.
    if InCombat() then return end

    local p = EnsurePopup()
    for _, entry in ipairs(entries) do
        if entry.key and not alertSeen[entry.key] then
            alertSeen[entry.key] = true
            alertEntries[#alertEntries + 1] = entry
        end
    end

    p.message:SetText(AlertText())
    p:Show()
    StartFlash()
end
ns.ShowAlert = ShowAlert

function ns.SuppressAlert()
    MarkSuppressed()
    if popup then popup:Hide() end
    StopFlash()
end

local combatWatcher = CreateFrame("Frame")
combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
combatWatcher:SetScript("OnEvent", function()
    -- Starting combat hides any alert already on screen so it never covers the
    -- combat UI. Hiding also marks the pending entries suppressed.
    if popup and popup:IsShown() then
        popup:Hide()
    else
        StopFlash()
    end
end)

function ns.TestAlert()
    ShowAlert({ { key = "__test", name = "Test cooldown" } })
end

function ns.PruneAlert()
    if not popup or not popup:IsShown() then return end

    local kept, seen = {}, {}
    for _, entry in ipairs(alertEntries) do
        local char = entry.remote and ns.Shared.chars[entry.charKey]
        if entry.key == "__test" or (char and char.tracking ~= false)
            or (not entry.remote and entry.known and entry.enabled and entry.itemCount ~= 0 and not entry.active) then
            kept[#kept + 1] = entry
            if entry.key then seen[entry.key] = true end
        end
    end
    alertEntries = kept
    alertSeen = seen

    if #kept == 0 then
        popup:Hide()
    else
        popup.message:SetText(AlertText())
    end
end

local function CraftTooltip(button, entry)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(entry.name)
    local _, hint = ns.CraftState(entry, GameTooltip)
    GameTooltip:AddLine(hint, 0.85, 0.85, 0.85)
    GameTooltip:Show()
end

local function CreateCraftButton(row, entry)
    local template = "UIPanelButtonTemplate"
    if entry.itemID then
        template = template .. ",SecureActionButtonTemplate"
    end
    local button = CreateFrame("Button", nil, row, template)
    button:SetSize(94, 22)
    button:SetPoint("BOTTOMRIGHT", -8, 5)
    if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
    if entry.itemID then
        button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
        button:SetAttribute("type1", "item")
        button:SetAttribute("item1", "item:" .. entry.itemID)
    else
        button:SetScript("OnClick", function() ns.ClickRecipe(entry) end)
    end
    button:SetScript("OnEnter", function(self) CraftTooltip(self, entry) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

local function UpdateCraftButton(row, entry)
    if not entry.known then
        if row.craft then row.craft:Hide() end
        return
    end
    row.craft = row.craft or CreateCraftButton(row, entry)
    local button = row.craft
    local action = ns.CraftState(entry)
    button:SetText(action or (entry.itemID and "Use" or "Craft"))
    button:SetEnabled(action ~= nil)
    button:Show()
    if GameTooltip:IsOwned(button) then CraftTooltip(button, entry) end
end

local function UpdateRows()
    if not frame or not frame:IsShown() or tab ~= "cooldowns" or InCombat() then return end
    local now = time()
    for _, entry in ipairs(ns.Entries) do
        local row = rows[entry.key]
        if row and row:IsShown() then
            row.check:SetChecked(entry.enabled)
            row.name:SetText(entry.name)
            local sub = entry.profession
            if entry.rank and entry.rank > 0 then
                sub = sub .. " " .. entry.rank
            end
            row.sub:SetText(sub .. (entry.enabled and "" or "  |cffaaaaaaAlerts off|r"))
            row.status:SetText(ns.GetEntryStatus(entry, now, true))
            row:SetAlpha(entry.known and 1 or 0.55)
            UpdateCraftButton(row, entry)
            row.icon:SetTexture(entry.icon or FALLBACK_ICON)
        end
    end
end

local function LayoutRows()
    if not frame or not content then return end
    local db = ns.DB
    if not db then return end

    local shown = 0
    for _, entry in ipairs(ns.Entries) do
        local row = rows[entry.key]
        local visible = (not db.onlyKnown) or entry.known
        row:SetShown(visible)
        if visible then
            shown = shown + 1
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(shown - 1) * ROW_HEIGHT)
            row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(shown - 1) * ROW_HEIGHT)
        end
    end

    content:SetHeight(math.max(1, shown * ROW_HEIGHT))
    if emptyText then
        emptyText:SetShown(tab == "cooldowns" and shown == 0)
    end
    if onlyKnownCheck then onlyKnownCheck:SetChecked(db.onlyKnown) end
end

local function FormatAgo(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return string.format("%dm ago", math.floor(seconds / 60)) end
    if seconds < 86400 then return string.format("%dh ago", math.floor(seconds / 3600)) end
    return string.format("%dd ago", math.floor(seconds / 86400))
end

local function CooldownStatusText(state, now)
    local readyAt = type(state) == "table" and tonumber(state.readyAt)
    if not readyAt then return "|cffaaaaaaChecking...|r" end
    if now < readyAt then
        return "|cffffff00" .. ns.FormatRemaining(readyAt - now) .. "|r"
    end
    return "|cff40ff40Ready|r"
end

local function CharacterDetails(char, now)
    local names, times = {}, {}
    local ready = 0
    for _, entry in ipairs(ns.Entries) do
        local state = type(char.cooldowns) == "table" and char.cooldowns[entry.key]
        if type(state) == "table" and state.known then
            names[#names + 1] = entry.name
            times[#times + 1] = CooldownStatusText(state, now)
            if tonumber(state.readyAt) and tonumber(state.readyAt) <= now then ready = ready + 1 end
        end
    end
    return names, times, ready
end

local function SortedCharacterKeys()
    local keys = {}
    local shared = ns.Shared
    if shared and type(shared.chars) == "table" then
        for key, char in pairs(shared.chars) do
            if type(char) == "table" then keys[#keys + 1] = key end
        end
    end
    local currentKey = ns.GetCurrentCharKey and ns.GetCurrentCharKey()
    table.sort(keys, function(a, b)
        if a == currentKey then return b ~= currentKey end
        if b == currentKey then return false end
        local ca, cb = shared.chars[a], shared.chars[b]
        local na = tostring(ca.name or a):lower()
        local nb = tostring(cb.name or b):lower()
        if na == nb then return a < b end
        return na < nb
    end)
    return keys
end

local function CreateCharacterRow(charKey)
    local row = CreateFrame("Frame", nil, charContent)
    row:SetHeight(CHAR_ROW_HEIGHT)
    row:EnableMouse(true)
    row.baseAlpha = 0.04

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, row.baseAlpha)

    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(22, 22)
    row.check:SetPoint("TOPLEFT", 4, -10)
    row.check:SetScript("OnClick", function(self)
        Click()
        ns.SetCharTracking(charKey, self:GetChecked())
    end)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 34, -5)
    row.name:SetWidth(285)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("LEFT")
    row.name:SetText("")

    row.sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.sub:SetPoint("TOPLEFT", 34, -22)
    row.sub:SetText("")

    row.status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.status:SetPoint("TOPRIGHT", -10, -7)
    row.status:SetJustifyH("RIGHT")
    row.status:SetText("")

    row.recipes = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.recipes:SetPoint("TOPLEFT", 34, -42)
    row.recipes:SetJustifyH("LEFT")
    row.recipes:SetSpacing(5)
    row.times = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.times:SetPoint("TOPRIGHT", -10, -42)
    row.times:SetJustifyH("RIGHT")
    row.times:SetSpacing(5)

    row:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(1, 1, 1, 0.12)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.Shared.chars[charKey].name or charKey)
        GameTooltip:AddLine("Check to receive alerts while playing another character.", 1, 1, 1)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(1, 1, 1, self.baseAlpha)
        GameTooltip:Hide()
    end)

    return row
end

local function LayoutCharacterRows()
    if not frame or not charContent then return end
    local keys = SortedCharacterKeys()
    local seen = {}
    for _, key in ipairs(keys) do
        local row = charRows[key] or CreateCharacterRow(key)
        charRows[key] = row
        seen[key] = true
        row:Show()
    end
    for key, row in pairs(charRows) do
        if not seen[key] then row:Hide() end
    end
    if charEmpty then charEmpty:SetShown(tab == "characters" and #keys == 0) end
    charContent.keys = keys
end

local function UpdateCharacterRows()
    if not frame or not frame:IsShown() or tab ~= "characters" then return end
    local shared = ns.Shared
    local now, height = time(), 0
    local currentKey = ns.GetCurrentCharKey()
    for _, key in ipairs(charContent.keys or {}) do
        local row = charRows[key]
        local char = shared.chars[key]
        if char and row:IsShown() then
            row.check:SetChecked(char.tracking ~= false)
            local nameText = char.name or key
            if key == currentKey then nameText = nameText .. " (you)" end
            row.name:SetText(nameText)
            local color = RAID_CLASS_COLORS and char.class and RAID_CLASS_COLORS[char.class]
            if color then
                row.name:SetTextColor(color.r, color.g, color.b)
            else
                row.name:SetTextColor(1, 1, 1)
            end
            local seen = tonumber(char.lastSeen)
            local last = seen and ("Last seen " .. FormatAgo(now - seen)) or "Last seen unknown"
            local names, times, ready = CharacterDetails(char, now)
            row.sub:SetText((key == currentKey and "Online now" or last)
                .. (char.tracking == false and "  |cffaaaaaaAlt alerts off|r" or ""))
            row.status:SetText(#names > 0 and (ready .. " of " .. #names .. " ready")
                or (char.scanned and "No tracked cooldowns" or "Log in to refresh"))
            row.recipes:SetText(table.concat(names, "\n"))
            row.times:SetText(table.concat(times, "\n"))
            local size = CHAR_ROW_HEIGHT + (#names > 0 and row.recipes:GetStringHeight() or 0)
            if row.offset ~= height or row.size ~= size then
                row.offset, row.size = height, size
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", charContent, "TOPLEFT", 0, -height)
                row:SetPoint("TOPRIGHT", charContent, "TOPRIGHT", 0, -height)
                row:SetHeight(size)
            end
            height = height + size
        end
    end
    charContent:SetHeight(math.max(1, height))
end

local function RefreshUI()
    if not frame or InCombat() then return end
    LayoutRows()
    UpdateRows()
    LayoutCharacterRows()
    UpdateCharacterRows()
end
ns.RefreshUI = RefreshUI

local function ShowTab(name)
    tab = name
    local onCooldowns = tab == "cooldowns"
    for _, widget in ipairs(cooldownControls) do
        widget:SetShown(onCooldowns)
    end
    if scroll then scroll:SetShown(onCooldowns) end
    charScroll:SetShown(not onCooldowns)
    charHint:SetShown(not onCooldowns)
    for key, button in pairs(tabButtons) do
        button:SetAlpha(key == tab and 1 or 0.55)
    end
    RefreshUI()
end
ns.ShowTab = ShowTab

local function CreateRow(entry, index)
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)

    row.baseAlpha = index % 2 == 0 and 0.025 or 0.05
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, row.baseAlpha)

    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(22, 22)
    row.check:SetPoint("LEFT", 2, 0)
    row.check:SetScript("OnClick", function(self)
        Click()
        ns.SetEnabled(entry, self:GetChecked())
    end)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetPoint("LEFT", 28, 0)
    row.icon:SetTexture(entry.icon or FALLBACK_ICON)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 64, -11)
    row.name:SetText(entry.name)

    row.sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.sub:SetPoint("BOTTOMLEFT", 64, 11)
    row.sub:SetTextColor(0.72, 0.72, 0.72)
    row.sub:SetText(entry.profession)

    row.status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.status:SetPoint("TOPRIGHT", -10, -6)
    row.status:SetJustifyH("RIGHT")
    row.status:SetText("")

    row:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(1, 1, 1, 0.12)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(entry.name, 1, 1, 1)
        GameTooltip:AddLine(entry.profession .. " - requires " .. entry.requiredSkill, 0.8, 0.8, 0.8)
        GameTooltip:AddLine(entry.known and "|cff40ff40Known|r" or "|cff9d9d9dNot known|r", 1, 1, 1)
        GameTooltip:AddLine(ns.GetEntryStatus(entry, time()), 1, 1, 1)
        if entry.known then ns.CraftState(entry, GameTooltip) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(1, 1, 1, self.baseAlpha)
        GameTooltip:Hide()
    end)

    rows[entry.key] = row
    return row
end

local function CreateUI()
    if InCombat() then
        DEFAULT_CHAT_FRAME:AddMessage("Craft Cooldown Alert: Use /cca status during combat.")
        return
    end
    if frame then return frame end
    local db = ns.DB
    if not db then return nil end

    frame = CreateFrame("Frame", "CraftCooldownAlertFrame", UIParent, "BackdropTemplate,SecureHandlerStateTemplate")
    -- The secure item button also protects its parents during combat.
    frame:SetAttribute("_onstate-combat", "if newstate == 'hide' then self:Hide() end")
    RegisterStateDriver(frame, "combat", "[combat] hide; idle")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.04, 0.04, 0.05, 0.97)
    frame:SetBackdropBorderColor(0.55, 0.5, 0.4, 1)
    frame:SetPoint("CENTER", UIParent, "CENTER", db.ui.x or 0, db.ui.y or 0)
    frame:Hide()

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(46)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SavePosition()
    end)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Craft Cooldown Alert")
    title:SetTextColor(1, 0.45, 0.45)

    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", 16, -32)
    subtitle:SetText("|cff9d9d9dCheck recipes for alerts. Hover over Craft to see materials.|r")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local cooldownsTab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    cooldownsTab:SetSize(104, 22)
    cooldownsTab:SetPoint("TOPLEFT", 12, -54)
    cooldownsTab:SetText("Cooldowns")
    cooldownsTab:SetScript("OnClick", function() ShowTab("cooldowns") end)
    tabButtons.cooldowns = cooldownsTab

    local charactersTab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    charactersTab:SetSize(104, 22)
    charactersTab:SetPoint("LEFT", cooldownsTab, "RIGHT", 6, 0)
    charactersTab:SetText("Characters")
    charactersTab:SetScript("OnClick", function() ShowTab("characters") end)
    tabButtons.characters = charactersTab

    onlyKnownCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    onlyKnownCheck:SetSize(24, 24)
    onlyKnownCheck:SetPoint("TOPLEFT", 10, -84)
    onlyKnownCheck:SetScript("OnClick", function(self)
        Click()
        db.onlyKnown = self:GetChecked() and true or false
        scroll:SetVerticalScroll(0)
        LayoutRows()
        UpdateRows()
    end)
    cooldownControls[#cooldownControls + 1] = onlyKnownCheck

    local onlyKnownLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    onlyKnownLabel:SetPoint("LEFT", onlyKnownCheck, "RIGHT", 2, 0)
    onlyKnownLabel:SetText("Only known")
    cooldownControls[#cooldownControls + 1] = onlyKnownLabel

    local test = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    test:SetSize(84, 22)
    test:SetPoint("TOPRIGHT", -12, -84)
    test:SetText("Test flash")
    test:SetScript("OnClick", function() ns.TestAlert() end)
    cooldownControls[#cooldownControls + 1] = test

    local disableShown = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    disableShown:SetSize(102, 22)
    disableShown:SetPoint("RIGHT", test, "LEFT", -6, 0)
    disableShown:SetText("Disable shown")
    disableShown:SetScript("OnClick", function() ns.SetAllShown(false) end)
    cooldownControls[#cooldownControls + 1] = disableShown

    local enableShown = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    enableShown:SetSize(96, 22)
    enableShown:SetPoint("RIGHT", disableShown, "LEFT", -6, 0)
    enableShown:SetText("Enable shown")
    enableShown:SetScript("OnClick", function() ns.SetAllShown(true) end)
    cooldownControls[#cooldownControls + 1] = enableShown

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -112)
    scroll:SetPoint("BOTTOMRIGHT", -30, 34)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 56, 1)
    scroll:SetScrollChild(content)

    emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 20)
    emptyText:SetText("|cff9d9d9dNo cooldowns shown.\nUntick \"Only known\" to see every tracked cooldown.|r")
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()

    charScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    charScroll:SetPoint("TOPLEFT", 12, -112)
    charScroll:SetPoint("BOTTOMRIGHT", -30, 34)
    charScroll:Hide()
    charHint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    charHint:SetPoint("TOPLEFT", 16, -89)
    charHint:SetText("Check a character to receive its alerts while playing another character.")

    charContent = CreateFrame("Frame", nil, charScroll)
    charContent:SetSize(WIDTH - 56, 1)
    charScroll:SetScrollChild(charContent)

    charEmpty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    charEmpty:SetPoint("CENTER", charScroll, "CENTER", 0, 20)
    charEmpty:SetText("|cff9d9d9dNo characters recorded yet.|r")
    charEmpty:SetJustifyH("CENTER")
    charEmpty:Hide()

    local footer = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer:SetPoint("BOTTOMLEFT", 16, 12)
    footer:SetText("|cff9d9d9d/cca test flashes - /cca status prints times|r")

    for index, entry in ipairs(ns.Entries) do
        CreateRow(entry, index)
    end

    frame:SetScript("OnShow", function()
        ShowTab(tab)
    end)
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.updateElapsed = (self.updateElapsed or 0) + elapsed
        if self.updateElapsed < 0.5 then return end
        self.updateElapsed = 0
        UpdateRows()
        UpdateCharacterRows()
    end)

    table.insert(UISpecialFrames, "CraftCooldownAlertFrame")
    ShowTab(tab)
    return frame
end

function ns.ToggleUI()
    local f = CreateUI()
    if not f then return end
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

function ns.ShowUI()
    local f = CreateUI()
    if f then f:Show() end
end

function ns.HideUI()
    if frame and not InCombat() then frame:Hide() end
end
