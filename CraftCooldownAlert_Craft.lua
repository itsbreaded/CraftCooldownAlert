local _, ns = ...

local function BagCount(id)
    if not (C_Item and C_Item.GetItemCount) then return end
    local ok, count = pcall(C_Item.GetItemCount, id, false)
    if ok and type(count) == "number" and not (issecretvalue and issecretvalue(count)) then
        return count
    end
end

-- Cache only the recipe, never inventory counts. An empty schematic can
-- become available after the player opens the profession for the first time.
local function Requirements(entry)
    if entry.materials then return entry.materials end
    if entry.itemID == 15846 then
        entry.materials = { { id = 15846, need = 1 }, { id = 8150, need = 1 } }
        return entry.materials
    end
    if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) then return end
    local ok, recipe = pcall(C_TradeSkillUI.GetRecipeSchematic, entry.spellID, false)
    if not ok or not recipe or not recipe.reagentSlotSchematics then return end
    local materials = {}
    for _, slot in ipairs(recipe.reagentSlotSchematics) do
        if slot.required ~= false and (not slot.reagentType
            or slot.reagentType == Enum.CraftingReagentType.Basic) then
            local choices = slot.reagents
            if not choices or not choices[1] or not choices[1].itemID then return end
            materials[#materials + 1] = { choices = choices, need = slot.quantityRequired or 1 }
        end
    end
    if #materials > 0 then entry.materials = materials end
    return entry.materials
end

local function MaterialCount(material)
    if material.id then return BagCount(material.id) end
    local count = 0
    for _, choice in ipairs(material.choices) do
        local n = choice.itemID and BagCount(choice.itemID)
        if not n then return end
        count = count + n
    end
    return count
end

local function ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if name then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return "Item #" .. id
end

local function AddMaterial(tooltip, material, count)
    local names = {}
    if material.id then
        names[1] = ItemName(material.id)
    else
        for _, choice in ipairs(material.choices) do
            if choice.itemID then names[#names + 1] = ItemName(choice.itemID) end
        end
    end
    local text = (count or "?") .. " / " .. material.need
    local missing = count and material.need - count
    if missing and missing > 0 then
        text = "|cffff6060" .. text .. "  (missing " .. missing .. ")|r"
    elseif count then
        text = "|cff60e890" .. text .. "|r"
    end
    tooltip:AddDoubleLine(table.concat(names, " or "), text, 1, 1, 1, 1, 1, 1)
end

local function ProfessionOpen(entry)
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return false end
    local info = C_TradeSkillUI.GetBaseProfessionInfo()
    return info and info.professionID == entry.skillLine
end

-- Reading the state never starts a craft. Only the button click can do that.
function ns.CraftState(entry, tooltip)
    if not entry.known then return nil, "Recipe not known" end
    if InCombatLockdown and InCombatLockdown() then return nil, "Unavailable in combat" end
    local materials = Requirements(entry)
    local problem
    if materials then
        if tooltip then tooltip:AddLine("In bags / required", 0.8, 0.8, 0.8) end
        for _, material in ipairs(materials) do
            local count = MaterialCount(material)
            if tooltip then AddMaterial(tooltip, material, count) end
            if not count then
                problem = "Bag counts unavailable"
            elseif count < material.need then
                problem = "Missing materials"
            end
        end
    end
    if entry.spellID and materials and C_TradeSkillUI.GetRecipeRequirements then
        local ok, requirements = pcall(C_TradeSkillUI.GetRecipeRequirements, entry.spellID)
        if ok and type(requirements) == "table" then
            for _, requirement in ipairs(requirements) do
                if requirement.met == false then
                    problem = "Requires " .. requirement.name
                    if tooltip then tooltip:AddLine(requirement.name, 1, 0.35, 0.35) end
                end
            end
        end
    end
    if entry.active ~= false then return nil, ns.GetEntryStatus(entry, time(), true) end
    if not materials then
        local canOpen = C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill
        return canOpen and "Open" or nil, "Open " .. entry.profession .. " to load reagent data."
    end
    if problem then return nil, problem end
    if entry.itemID then return "Use", "Use Salt Shaker once." end
    if not C_TradeSkillUI.CraftRecipe then return nil, "Crafting unavailable" end
    if not ProfessionOpen(entry) then
        return "Open", "Open " .. entry.profession .. ", then click Craft here."
    end
    return "Craft", "Craft one " .. entry.name .. "."
end

local function Message(entry, text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff6060" .. entry.name .. "|r - " .. text)
end

function ns.ClickRecipe(entry)
    if entry.itemID or (InCombatLockdown and InCombatLockdown()) then return end
    ns.Evaluate()
    local action, reason = ns.CraftState(entry)
    if not action then return Message(entry, reason) end

    -- Forever can accept a profession open and silently ignore a craft
    -- in the same click. Keep the two actions on separate player clicks.
    local api = C_TradeSkillUI
    if action == "Open" then
        local ok, opened = pcall(api.OpenTradeSkill, entry.skillLine)
        if not ok or not opened then
            return Message(entry, "Could not open " .. entry.profession .. ".")
        end
        if ns.RefreshUI then ns.RefreshUI() end
        return
    end
    local info = api.GetRecipeInfo(entry.spellID)
    if not info or info.disabled or info.craftable == false then
        return Message(entry, "Recipe unavailable. Check the requirements in " .. entry.profession .. ".")
    end
    local ok, result = pcall(api.CraftRecipe, info.recipeID or entry.spellID, 1, {}, nil, nil, false)
    if not ok or result == false then
        return Message(entry, ok and "Craft failed." or tostring(result))
    end
    -- CraftRecipe returns nothing even if the client ignores the request.
    -- Check for a cast or cooldown, but never retry a craft automatically.
    C_Timer.After(2, function()
        if not entry.active and not UnitCastingInfo("player") then
            Message(entry, "No cast detected. Check " .. entry.profession .. " for missing requirements.")
        end
    end)
end
