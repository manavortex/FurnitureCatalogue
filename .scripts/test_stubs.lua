-- Stubs and fake data for headless only

-- create missing functions
if not string.lower then
  string.lower = function(s)
    return (s:gsub("%u", function(c)
      return string.char(string.byte(c) + 32)
    end))
  end
end
if not string.upper then
  string.upper = function(s)
    return (s:gsub("%l", function(c)
      return string.char(string.byte(c) - 32)
    end))
  end
end
_G.zo_strlower = _G.zo_strlower or string.lower
_G.zo_strupper = _G.zo_strupper or string.upper
-- ASCII is close enough for the English test strings
_G.LocaleAwareToLower = _G.LocaleAwareToLower or _G.zo_strlower

-- ---------------------------
-- ESO events
-- ---------------------------
do
  local nextId = 65536
  for _, name in ipairs({
    "EVENT_ADD_ON_LOADED",
    "EVENT_PLAYER_ACTIVATED",
    "EVENT_PLAYER_DEACTIVATED",
    "EVENT_INTERFACE_SETTING_CHANGED",
    "EVENT_INVENTORY_SINGLE_SLOT_UPDATE",
    "EVENT_INVENTORY_FULL_UPDATE",
    "EVENT_CRAFT_COMPLETED",
    "EVENT_END_CRAFTING_STATION_INTERACT",
  }) do
    if not _G[name] then
      _G[name] = nextId
    end
    nextId = nextId + 1
  end
end

-- ---------------------------
-- ESO API
-- (not 100% functionality, just prevents crashes)
-- ---------------------------

-- need it for zo_strformat °__°
if not _G.LocalizeString then
  _G.LocalizeString = function(fmt, ...)
    if type(fmt) ~= "string" then
      return tostring(fmt)
    end
    local args = { ... }
    -- grammar markers are the game's job
    return (fmt:gsub("<<%a*:?(%d)>>", function(n)
      return tostring(args[tonumber(n)])
    end))
  end
end
_G.GetDisplayName = _G.GetDisplayName or function()
  return "@EatsYourBugs"
end

-- Ingame is fine with nil, ESOLua is not. That's why we fake it here to behave like it does ingame.
local nativeSplit = _G.zo_strsplit
_G.zo_strsplit = function(sep, str)
  if type(str) ~= "string" then
    return
  end
  if nativeSplit then
    return nativeSplit(sep, str)
  end
  local parts, pat = {}, "(.-)" .. sep:gsub("(%p)", "%%%1")
  for piece in (str .. sep):gmatch(pat) do
    parts[#parts + 1] = piece
  end
  return unpack(parts)
end

-- placeholder name returner (id 0 means "nothing of this kind")
local function name_api(name)
  return function(id)
    if id == 0 then
      return ""
    end
    return name .. "(" .. tostring(id) .. ")"
  end
end
for _, name in ipairs({
  "GetCraftingSkillName",
  "GetCrownCrateName",
  "GetSkillLineNameById",
  "GetCollectibleName",
  "GetQuestName",
  "GetUnitName",
  "GetAchievementLink",
  "GetZoneNameById",
  "GetFurnitureCategoryInfo",
}) do
  if not _G[name] then
    _G[name] = name_api(name)
  end
end

-- Furnishing category vocabulary: a small fake tree, enough for a consumer that
-- enumerates it. Ids are spread so a category and a subcategory never collide.
_G.GetNumFurnitureCategories = _G.GetNumFurnitureCategories or function()
  return 3
end
_G.GetFurnitureCategoryId = _G.GetFurnitureCategoryId or function(categoryIndex)
  return categoryIndex
end
_G.GetNumFurnitureSubcategories = _G.GetNumFurnitureSubcategories or function()
  return 2
end
_G.GetFurnitureSubcategoryId = _G.GetFurnitureSubcategoryId
  or function(categoryIndex, subcategoryIndex)
    return 100 * categoryIndex + subcategoryIndex
  end

-- Locale strings, modelled the way the client does it: ZO_CreateStringId puts a
-- NUMBER in the global and GetString resolves it back to the text.
--
-- The earlier stub put the text straight into the global, which made an id and its
-- rendered text the same value - so a record publishing GetString(id) instead of id
-- was indistinguishable from one publishing the id, and any test for that stayed
-- green over the defect. The de-baked source records are exactly that contract.
do
  local strings = {}
  local nextStringId = 1048576

  local realCreate = _G.ZO_CreateStringId
  _G.ZO_CreateStringId = function(id, value, ...)
    if realCreate then
      realCreate(id, value, ...)
    end
    if type(_G[id]) ~= "number" then
      _G[id] = nextStringId
      nextStringId = nextStringId + 1
    end
    strings[_G[id]] = value
  end

  local realGetString = _G.GetString
  _G.GetString = function(stringId, ...)
    if strings[stringId] then
      return strings[stringId]
    end
    -- a string id we were handed as text: pass it through rather than blanking it,
    -- so a client-defined SI_* the stubs never saw still renders as something
    if type(stringId) == "string" then
      return stringId
    end
    return (realGetString and realGetString(stringId, ...)) or ""
  end
end

-- Every SI_MONSTERSOCIALCLASS* is nil here and a test then sees no npc class at all, so we apply ids to work around this
for i = 1, 47 do
  local name = "SI_MONSTERSOCIALCLASS" .. i
  if _G[name] == nil then
    _G[name] = 2000000 + i
    ZO_CreateStringId(name, "npcClass" .. i)
  end
end

-- Just in case those are not available in ESOLUA
for _, name in ipairs({
  "IsItemLinkFurnitureRecipe",
  "IsItemLinkRecipeKnown",
  "IsFurniture",
  "IsAccountKnown",
  "IsCharKnown",
  "IsProtectedFunction",
}) do
  if not _G[name] then
    _G[name] = function()
      return false
    end
  end
end

-- need link parser so headless can build DB
local function link_id(link)
  if type(link) == "number" then
    return link
  end
  if type(link) ~= "string" then
    return nil
  end
  return tonumber(link:match(":item:(%d+)"))
end

local function make_link(itemId)
  return string.format("|H1:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h", itemId)
end

do
  _G.GetItemLinkItemId = function(link)
    return link_id(link) or 0
  end
  _G.GetItemLinkName = function(link)
    local id = link_id(link)
    return id and ("Item#" .. id) or ""
  end
  _G.IsItemLinkPlaceableFurniture = function(link)
    return link_id(link) ~= nil
  end
  _G.GetItemLinkItemType = function(link)
    return link_id(link) and (ITEMTYPE_FURNISHING or 61) or 0
  end
end

-- furnishing category lookup
_G.GetItemLinkFurnitureDataId = _G.GetItemLinkFurnitureDataId or function()
  return 0
end
_G.GetFurnitureDataCategoryInfo = _G.GetFurnitureDataCategoryInfo or function()
  return 0, 0
end

-- recipe/count (no recipe DB)
for _, name in ipairs({
  "GetNumRecipeLists",
  "GetNumRecipes",
  "GetItemLinkRecipeNumIngredients",
  "GetItemLinkRecipeCraftingSkillType",
  "GetItemLinkCraftingSkillType",
}) do
  if not _G[name] then
    _G[name] = function()
      return 0
    end
  end
end
_G.GetRecipeInfo = _G.GetRecipeInfo or function()
  return nil, nil, 0
end
_G.GetItemLinkGrantedRecipeIndices = _G.GetItemLinkGrantedRecipeIndices or function()
  return nil, nil
end
for _, name in ipairs({
  "GetItemLinkRecipeIngredientInfo",
  "GetItemLinkRecipeIngredientItemLink",
  "GetRecipeIngredientItemInfo",
  "GetRecipeIngredientItemLink",
}) do
  if not _G[name] then
    _G[name] = function()
      return "", 0, 0
    end
  end
end

_G.ClearTooltip = _G.ClearTooltip or function() end
_G.SLASH_COMMANDS = _G.SLASH_COMMANDS or {}

-- name is first return, search index resolves achievement ids through it
_G.GetAchievementInfo = _G.GetAchievementInfo
  or function(achievementId)
    return "Achievement#" .. tostring(achievementId), "", 0, "", false
  end

-- Furniture recipes craft a *different* item, so fake should be different too
-- recipeId + FURC_TEST_RESULT_OFFSET.
FURC_TEST_RESULT_OFFSET = 500000

local recipeIds
local function isRecipeId(itemId)
  local database = LibFurnitureCatalogue and LibFurnitureCatalogue.Internal.GeneratedDatabase
  if database then
    return database.blueprints[itemId] ~= nil
  end
  if nil == itemId then
    return false
  end
  if nil == recipeIds then
    -- data files are loaded after the stubs, so populate on first use
    if nil == FurC or nil == FurC.Recipes then
      return false
    end
    recipeIds = {}
    for _, versionData in pairs(FurC.Recipes) do
      for _, id in ipairs(versionData) do
        recipeIds[id] = true
      end
    end
    for _, tbl in ipairs({ FurC.RolisRecipes or {}, FurC.FaustinaRecipes or {} }) do
      for _, versionData in pairs(tbl) do
        for id in pairs(versionData) do
          recipeIds[id] = true
        end
      end
    end
    for _, folioData in pairs(FurC.FurnishingFolios or {}) do
      for _, id in ipairs(folioData.contents or {}) do
        recipeIds[id] = true
      end
    end
    for _, id in pairs(FurC.RumourRecipes or {}) do
      recipeIds[id] = true
    end
  end
  return recipeIds[itemId] == true
end
_G.FurCTest_IsRecipeId = isRecipeId

_G.IsItemLinkFurnitureRecipe = function(link)
  return isRecipeId(link_id(link))
end

_G.GetItemLinkRecipeResultItemLink = function(link)
  local itemId = link_id(link)
  local database = LibFurnitureCatalogue and LibFurnitureCatalogue.Internal.GeneratedDatabase
  if database then
    local result = database.blueprints[itemId]
    return result and result ~= 0 and make_link(result) or ""
  end
  if not isRecipeId(itemId) then
    return ""
  end
  return make_link(itemId + FURC_TEST_RESULT_OFFSET)
end

_G.SafeAddVersion = _G.SafeAddVersion or function() end

_G.ZO_CURRENCY_FORMAT_AMOUNT_NAME = _G.ZO_CURRENCY_FORMAT_AMOUNT_NAME or 1
_G.ZO_CURRENCY_FORMAT_WHITE_AMOUNT_WHITE_NAME = _G.ZO_CURRENCY_FORMAT_WHITE_AMOUNT_WHITE_NAME or 2
_G.ZO_CURRENCY_FORMAT_PARENTHETICAL_AMOUNT = _G.ZO_CURRENCY_FORMAT_PARENTHETICAL_AMOUNT or 3
_G.ZO_CURRENCY_FORMAT_AMOUNT_ICON = _G.ZO_CURRENCY_FORMAT_AMOUNT_ICON or 4
_G.ZO_CURRENCY_FORMAT_WHITE_AMOUNT_ICON = _G.ZO_CURRENCY_FORMAT_WHITE_AMOUNT_ICON or 5

do
  local currencyTypes = {
    CURT_NONE = 0,
    CURT_MONEY = 1,
    CURT_ALLIANCE_POINTS = 2,
    CURT_TELVAR_STONES = 3,
    CURT_WRIT_VOUCHERS = 4,
    CURT_CHAOTIC_CREATIA = 5,
    CURT_CROWN_GEMS = 6,
    CURT_CROWNS = 7,
    CURT_STYLE_STONES = 8,
    CURT_EVENT_TICKETS = 9,
    CURT_UNDAUNTED_KEYS = 10,
    CURT_ENDEAVOR_SEALS = 11,
    CURT_ARCHIVAL_FORTUNES = 12,
    CURT_ENDLESS_DUNGEON = 12, -- deprecated alias of CURT_ARCHIVAL_FORTUNES
    CURT_TRADE_BARS = 9,
    CURT_TOME_POINTS = 14,
  }
  for name, id in pairs(currencyTypes) do
    _G[name] = _G[name] or id
  end
end

-- Formatter used while data files bake price strings into DB
-- |cffd7001,234|r|u0:6%:currency:|u|t16:16:EsoUI/Art/currency/currency_gold.dds|t
do
  local COLOUR = "ffd700"
  local ICON = "|t16:16:EsoUI/Art/currency/currency_gold.dds|t"

  local function groupDigits(amount)
    local str = string.format("%d", tonumber(amount) or 0)
    local replaced
    repeat
      str, replaced = str:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
    until replaced == 0
    return str
  end

  _G.ZO_Currency_FormatKeyboard = _G.ZO_Currency_FormatKeyboard
    or function(_, amount, formatType)
      local coloured = string.format("|c%s%s|r", COLOUR, groupDigits(amount))
      if formatType == _G.ZO_CURRENCY_FORMAT_PARENTHETICAL_AMOUNT then
        return string.format("(%s)", groupDigits(amount))
      end
      if formatType == _G.ZO_CURRENCY_FORMAT_AMOUNT_ICON or formatType == _G.ZO_CURRENCY_FORMAT_WHITE_AMOUNT_ICON then
        return string.format("%s|u0:6%%:currency:|u%s", coloured, ICON)
      end
      return coloured
    end
end

-- currencies: ids, names and icon a price is formatted with
do
  local nextCurrency = 1
  for _, key in ipairs({
    "MONEY",
    "CROWNS",
    "CROWN_GEMS",
    "ALLIANCE_POINTS",
    "TELVAR_STONES",
    "WRIT_VOUCHERS",
    "TRADE_BARS",
    "UNDAUNTED_KEYS",
    "SEALS",
    "STYLE_STONES",
    "TRANSMUTE_CRYSTALS",
    "ARCHIVAL_FORTUNES",
    "IMPERIAL_FRAGMENTS",
    "TOME_POINTS",
    "TOME_TOKENS",
    "TOME_POINT_CACHES",
    "TOME_CHALLENGE_REROLLS",
  }) do
    if not _G["CURT_" .. key] then
      _G["CURT_" .. key] = nextCurrency
    end
    nextCurrency = nextCurrency + 1
  end
end
_G.GetCurrencyName = _G.GetCurrencyName or function(currencyType)
  return "Currency" .. tostring(currencyType)
end
_G.GetCurrencyKeyboardIcon = _G.GetCurrencyKeyboardIcon
  or function(currencyType)
    return "/esoui/art/currency/currency_" .. tostring(currencyType) .. "_mipmap.dds"
  end

_G.GetNumZones = _G.GetNumZones or function()
  return 0
end

-- ---------------------------
-- Libraries
-- ---------------------------
-- LibAsync: queue, don't run
do
  local Task = {}
  Task.__index = Task
  function Task:Call(fn, ...)
    if fn then
      self._queue = self._queue or {}
      self._queue[#self._queue + 1] = fn
    end
    return self
  end
  Task.Then, Task.Finally = Task.Call, Task.Call
  function Task:GetName()
    return self._name
  end
  function Task:Do(fn)
    if fn then
      fn()
    end
    return self
  end
  function Task:OnError(fn)
    self.onError = fn
    return self
  end
  for _, m in ipairs({ "Cancel", "Suspend", "Resume", "For", "StopTimer" }) do
    Task[m] = function(self)
      return self
    end
  end
  _G.LibAsync = _G.LibAsync
    or {
      Create = function(_, name)
        return setmetatable({ _name = name }, Task)
      end,
    }
end

-- LibAddonMenu
if not _G.LibAddonMenu2 then
  local function ctrl()
    return setmetatable({}, {
      __index = function()
        return ctrl
      end,
    })
  end
  _G.LibAddonMenu2 = {
    RegisterAddonPanel = function()
      return ctrl()
    end,
    RegisterOptionControls = function()
      return ctrl()
    end,
    RegisterWidget = function()
      return true
    end,
    util = setmetatable({}, {
      __index = function()
        return function() end
      end,
    }),
  }
end

-- LibCustomMenu
if not _G.LibCustomMenu then
  _G.LibCustomMenu = setmetatable({
    CATEGORY_EARLY = 1,
    CATEGORY_PRIMARY = 2,
    CATEGORY_SECONDARY = 3,
    CATEGORY_LATE = 4,
  }, {
    __index = function()
      return function() end
    end,
  })
end

-- ---------------------------
-- XML/GUI
-- (have to catch all of that stuff to avoid errors, oof)
-- ---------------------------
do
  local function fake_ctrl()
    local ctrl = {}
    setmetatable(ctrl, {
      __index = function(_, k)
        if k == "IsHidden" or k == "IsControlHidden" then
          return function()
            return true
          end
        end
        return ctrl
      end,
      __call = function()
        return ctrl
      end,
    })
    return ctrl
  end
  for _, name in ipairs({
    "PLAYER_INVENTORY",
    -- FurCDev
    "FurCDevControl",
    "FurCDevControlBox",
    -- FurC
    "FurCGui",
    "FurCGui_Empty",
    "FurCGui_Header",
    "FurCGui_Header_SortBar",
    "FurCGui_Header_SortBar_Name",
    "FurCGui_Header_SortBar_Name_Button",
    "FurCGui_Header_SortBar_Description",
    "FurCGui_ListHolder",
    "FurCGui_ListHolder_Slider",
    "FurCGui_Wait",
    "FurCGui_Header_Bar1_TemplateLarge",
    "FurCGui_Header_Bar1_TemplateTiny",
    "FurC_CraftingTypeFilterButton",
    "FurC_DropdownCharacter",
    "FurC_DropdownSource",
    "FurC_DropdownVersion",
    "FurC_Label",
    "FurC_QualityFilter",
    "FurC_QualityFilterButton",
    "FurC_RecipeCount",
    "FurC_Search",
    "FurC_SearchBox",
    "FurC_ShowCrowns",
    "FurC_ShowRumours",
    "FurC_ShowRumoursGlow",
    "FurC_SlotIconKnownNo",
    "FurC_SlotIconKnownYes",
    "FurC_SlotTemplate",
    "FurC_SlotTemplateTiny",
    "FurC_TypeFilter",
  }) do
    if not _G[name] then
      _G[name] = fake_ctrl()
    end
  end
end
