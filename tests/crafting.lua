-- Run with Lua 5.1 from the addon directory.
local ns = { Evaluate = function() end, GetEntryStatus = function() return "Busy" end }
assert(loadfile("CraftCooldownAlert_Craft.lua"))("CraftCooldownAlert", ns)
local bags = { [14256] = 1, [15846] = 1, [8150] = 0 }
local combat, loaded = false, false
local crafts, opens = 0, 0
local current, missing, pending
local messages = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) messages[#messages + 1] = msg end }
ProfessionsFrame = { IsShown = function() return current ~= nil end }
C_Timer = { After = function(_, fn) pending = fn end }
function UnitCastingInfo() return nil end
function time() return 100 end
function InCombatLockdown() return combat end
Enum = { CraftingReagentType = { Basic = 1 } }
C_Item = {
    GetItemCount = function(id, bank) assert(not bank) return bags[id] end,
    GetItemNameByID = function(id) return tostring(id) end,
}
C_TradeSkillUI = {
    GetRecipeSchematic = function(id)
        if not loaded then return end
        return { reagentSlotSchematics = {
            { reagentType = 1, reagents = { { itemID = 14256 } }, quantityRequired = 2 },
            { required = false, reagents = { { itemID = 1 } } },
        } }
    end,
    GetBaseProfessionInfo = function() return { professionID = current } end,
    GetRecipeInfo = function(id) return { recipeID = id, craftable = true } end,
    GetRecipeRequirements = function()
        return { { name = "Tool", met = not missing } }
    end,
    CraftRecipe = function(id, n)
        assert(current == 197)
        assert(id == 18560 and n == 1)
        crafts = crafts + 1
    end,
    OpenTradeSkill = function(id)
        assert(id == 197)
        opens = opens + 1
        current = id
        return true
    end,
}
local recipe = { name = "Mooncloth", profession = "Tailoring", spellID = 18560,
    skillLine = 197, known = true, active = false }
assert(ns.CraftState(recipe) == "Open")
ns.ClickRecipe(recipe)
assert(opens == 1 and crafts == 0)
loaded = true
local tooltip = { AddLine = function() end, AddDoubleLine = function(self, name, text)
    self.text = name .. text
end }
assert(not ns.CraftState(recipe, tooltip))
assert(tooltip.text:find("14256") and tooltip.text:find("missing 1"))
bags[14256] = 2
assert(ns.CraftState(recipe) == "Craft")
bags[14256] = 0
ns.ClickRecipe(recipe)
bags[14256] = 2
combat = true
ns.ClickRecipe(recipe)
combat, recipe.active = false, true
ns.ClickRecipe(recipe)
recipe.active, recipe.known = false, false
ns.ClickRecipe(recipe)
assert(crafts == 0)
recipe.known = true
missing = true
ns.ClickRecipe(recipe)
assert(crafts == 0 and messages[#messages]:find("Requires Tool"))
missing = false
current = nil
assert(ns.CraftState(recipe) == "Open")
ns.ClickRecipe(recipe)
assert(crafts == 0 and opens == 2)
assert(ns.CraftState(recipe) == "Craft")
ns.ClickRecipe(recipe)
assert(crafts == 1 and opens == 2)
pending()
assert(messages[#messages]:find("No cast detected") and crafts == 1)
local salt = { known = true, active = false, itemID = 15846 }
assert(not ns.CraftState(salt))
bags[8150] = 1
assert(ns.CraftState(salt) == "Use")
bags[15846] = 0
assert(not ns.CraftState(salt))
print("Crafting checks passed")
