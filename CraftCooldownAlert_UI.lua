local addonName, ns = ...

local ROW_HEIGHT = 32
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

local function Click()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

local function SavePosition()
    local db = ns.DB
    if not db or not frame then return end
    local scale = UIParent:GetEffectiveScale()
    local fx, fy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if scale and scale > 0 and fx and fy and ux and uy then
        db.ui.x = (fx - ux) / scale
        db.ui.y = (fy - uy) / scale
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
        names[i] = entry.name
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
    manage:SetScript("OnClick", function() ns.ShowUI() end)

    popup:SetScript("OnHide", function()
        MarkSuppressed()
        StopFlash()
    end)

    table.insert(UISpecialFrames, "CraftCooldownAlertPopup")
    return popup
end

local function ShowAlert(entries)
    if type(entries) ~= "table" or #entries == 0 then return end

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

function ns.TestAlert()
    ShowAlert({ { key = "__test", name = "Test cooldown" } })
end

function ns.PruneAlert()
    if not popup or not popup:IsShown() then return end

    local kept, seen = {}, {}
    for _, entry in ipairs(alertEntries) do
        if not entry.active then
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

local function UpdateRows()
    if not frame or not frame:IsShown() then return end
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
            row.sub:SetText(sub)
            row.status:SetText(ns.GetEntryStatus(entry, now))
            row:SetAlpha(entry.enabled and 1 or 0.55)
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
            row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        end
    end

    content:SetHeight(math.max(1, shown * ROW_HEIGHT))
    if emptyText then
        if shown == 0 then emptyText:Show() else emptyText:Hide() end
    end
    if onlyKnownCheck then onlyKnownCheck:SetChecked(db.onlyKnown) end
end

local function RefreshUI()
    if not frame then return end
    LayoutRows()
    UpdateRows()
end
ns.RefreshUI = RefreshUI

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
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 28, 0)
    row.icon:SetTexture(entry.icon or FALLBACK_ICON)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 58, -4)
    row.name:SetText(entry.name)

    row.sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.sub:SetPoint("BOTTOMLEFT", 58, 4)
    row.sub:SetText(entry.profession)

    row.status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.status:SetPoint("RIGHT", -6, 0)
    row.status:SetJustifyH("RIGHT")
    row.status:SetText("")

    row:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(1, 1, 1, 0.12)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(entry.name, 1, 1, 1)
        GameTooltip:AddLine(entry.profession .. " - requires " .. entry.requiredSkill, 0.8, 0.8, 0.8)
        GameTooltip:AddLine(entry.known and "|cff40ff40Known|r" or "|cff9d9d9dNot known|r", 1, 1, 1)
        GameTooltip:AddLine(ns.GetEntryStatus(entry, time()), 1, 1, 1)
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
    if frame then return frame end
    local db = ns.DB
    if not db then return nil end

    frame = CreateFrame("Frame", "CraftCooldownAlertFrame", UIParent, "BackdropTemplate")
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
    subtitle:SetText("|cff9d9d9dScreen flash when a tracked cooldown is ready.|r")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    onlyKnownCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    onlyKnownCheck:SetSize(24, 24)
    onlyKnownCheck:SetPoint("TOPLEFT", 12, -54)
    onlyKnownCheck:SetScript("OnClick", function(self)
        Click()
        db.onlyKnown = self:GetChecked() and true or false
        LayoutRows()
        UpdateRows()
    end)

    local onlyKnownLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    onlyKnownLabel:SetPoint("LEFT", onlyKnownCheck, "RIGHT", 2, 0)
    onlyKnownLabel:SetText("Only known")

    local test = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    test:SetSize(84, 22)
    test:SetPoint("TOPRIGHT", -12, -54)
    test:SetText("Test flash")
    test:SetScript("OnClick", function() ns.TestAlert() end)

    local disableShown = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    disableShown:SetSize(102, 22)
    disableShown:SetPoint("RIGHT", test, "LEFT", -6, 0)
    disableShown:SetText("Disable shown")
    disableShown:SetScript("OnClick", function() ns.SetAllShown(false) end)

    local enableShown = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    enableShown:SetSize(96, 22)
    enableShown:SetPoint("RIGHT", disableShown, "LEFT", -6, 0)
    enableShown:SetText("Enable shown")
    enableShown:SetScript("OnClick", function() ns.SetAllShown(true) end)

    scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -82)
    scroll:SetPoint("BOTTOMRIGHT", -30, 34)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 56, 1)
    scroll:SetScrollChild(content)

    emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 20)
    emptyText:SetText("|cff9d9d9dNo cooldowns shown.\nUntick \"Only known\" to see every tracked cooldown.|r")
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()

    local footer = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer:SetPoint("BOTTOMLEFT", 16, 12)
    footer:SetText("|cff9d9d9d/cca test flashes - /cca status prints times|r")

    for index, entry in ipairs(ns.Entries) do
        CreateRow(entry, index)
    end

    frame:SetScript("OnShow", function()
        LayoutRows()
        UpdateRows()
    end)
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.updateElapsed = (self.updateElapsed or 0) + elapsed
        if self.updateElapsed < 0.5 then return end
        self.updateElapsed = 0
        UpdateRows()
    end)

    table.insert(UISpecialFrames, "CraftCooldownAlertFrame")
    LayoutRows()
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
    if frame then frame:Hide() end
end
