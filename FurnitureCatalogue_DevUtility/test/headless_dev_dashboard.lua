-- Run from the addon root with ESOLua
FurCDev = {}
FurC = { Logger = { Debug = function() end } }
LibFurnitureCatalogue = { Internal = {} }
local formatCalls = 0

local rendered = {
  ["élan^m"] = "Élan",
  ["höhle^f"] = "Höhle",
  ["дом^m"] = "Дом",
  ["森^n"] = "森",
}
function zo_strformat(template, raw, second)
  if template == "<<1>>: <<2>>" then
    return tostring(raw) .. ": " .. second
  end
  assert(template == "<<C:1>>", "every search name must use capitalising game formatting")
  assert(not raw:find("|", 1, true), "strip display markup before formatting")
  formatCalls = formatCalls + 1
  return rendered[raw] or raw
end
function NonContiguousCount(t)
  local count = 0
  for _ in pairs(t) do
    count = count + 1
  end
  return count
end
function GetNumZones()
  return 1
end
function GetNumAchievementCategories()
  return 1
end
function GetAchievementCategoryInfo()
  return "category", 0, 1
end
function GetAchievementId()
  return 11
end
function GetFirstAchievementInLine()
  return 0
end
function GetNextAchievementInLine()
  return 0
end
function GetAchievementInfo()
  return "|c00ff00élan^m|r"
end
function GetQuestName(id)
  return id == 12 and "höhle^f" or ""
end
function GetTotalCollectiblesByCategoryType()
  return 1
end
function GetCollectibleIdFromType()
  return 13
end
function GetCollectibleName()
  return "дом^m"
end
function GetCollectibleReferenceId()
  return 23
end
function GetHouseZoneId()
  return 1
end
function GetZoneNameById(id)
  return id == 1 and "森^n" or ""
end
dofile("../LFC/LibFurnitureCatalogue/Format.lua")
dofile("FurnitureCatalogue_DevUtility/Internal.lua")
FurCDev.Internal.BuildAchievementTable()
FurCDev.Internal.BuildQuestTable()
FurCDev.Internal.BuildHouseTable()
FurCDev.Internal.BuildZoneTable()
assert(FurCDev.Achievements[11] == "Élan")
assert(FurCDev.Quests[12] == "Höhle")
assert(FurCDev.Houses[13] == "Дом")
assert(FurCDev.Zones[1] == "森" and FurCDev.HouseMeta[13].zone == "森")
assert(FurCDev.Internal.FormatName("one\ntwo\tthree") == "one two three")
assert(formatCalls >= 5)

function LocaleAwareToLower(value)
  return (
    value:gsub("É", "é"):gsub("Д", "д"):gsub("Ö", "ö"):gsub("[A-Z]", function(c)
      return string.char(string.byte(c) + 32)
    end)
  )
end
dofile("FurnitureCatalogue_DevUtility/Public.lua")
assert(FurCDev.GetAchievementId("élan^m") == 11, "formatted names must still resolve from vendor requirements")
assert(FurCDev.GetAchievementId("ÉLAN") == 11)
FurCDev.Achievements[14] = "Élan"
assert(FurCDev.GetAchievementId("Élan") == 0, "a name two achievements share resolves to no id")
FurCDev.Achievements[14] = nil
assert(FurCDev.FindAchievement("é")[1] == "11: Élan")
assert(FurCDev.FindQuest("HÖHLE")[12] == "Höhle")
assert(FurCDev.FindZone("森")[1] == "森")
assert(next(FurCDev.FindAchievement("%")) == nil, "queries are literal text, not Lua patterns")

local header, readyCallback
local currentState, count = "building", 0
local callbacks = {}
LibFurnitureCatalogue.API = {
  GetFurnitureCategories = function()
    return { [2] = { name = "дом^m", parent = 0, order = 2 }, [135] = { name = "", parent = 2, order = 1 } }
  end,
  Events = { SCAN_STARTED = "start", SCAN_COMPLETE = "complete", SCAN_FAILED = "failed" },
  IsReady = function()
    return currentState == "ready"
  end,
  GetState = function()
    return currentState
  end,
  GetEntryCount = function()
    assert(currentState == "ready", "do not report a partial build as a complete count")
    return count
  end,
  RegisterCallback = function(event, callback)
    callbacks[event] = callback
  end,
  OnReady = function(callback)
    readyCallback = callback
  end,
}
FurCDevControl_Header = {
  SetText = function(_, text)
    header = text
  end,
}
function GetAPIVersion()
  return 101051
end
function GetCVar()
  return "en"
end
dofile("FurnitureCatalogue_DevUtility/GUI.lua")
FurCDev.InitHeader()
assert(header:find("Catalogue: building", 1, true))
assert(not header:find("0 items", 1, true) and not header:find("no scan yet", 1, true))
currentState, count = "ready", 8537
readyCallback()
assert(header:find("8537 items", 1, true))
currentState = "building"
callbacks.start()
assert(header:find("Catalogue: building", 1, true))
currentState, count = "ready", 8538
callbacks.complete()
assert(header:find("8538 items", 1, true))
currentState = "failed"
callbacks.failed()
assert(header:find("Catalogue: failed", 1, true))
FurCDev.SetScanSummary("Scanning IDs: 250 / 1000")
assert(header:find("Scanning IDs: 250 / 1000", 1, true))

local crateCalls = 0
local firstCrate, laterCrate = 4, 137
function GetCrownCrateName(id)
  crateCalls = crateCalls + 1
  if id == firstCrate then
    return "Test Crate"
  elseif id == laterCrate then
    return "|c00ff00élan^m|r"
  elseif id < laterCrate then
    return ""
  end
end
FurCDev.InitDashboard()
assert(crateCalls == 0)
FurCDev.SelectTab("crates")
assert(header:find("Crown Crates: 2 / 2 matches", 1, true), header)
local scanned = crateCalls
for _, query in ipairs({ "ÉLAN", tostring(laterCrate) }) do
  FurCDev.OnSearch({
    GetText = function()
      return query
    end,
  }, "crates")
  assert(header:find("Crown Crates: 1 / 2 matches", 1, true), header)
end
assert(crateCalls == scanned, "filtering should reuse the crate list")

dofile("FurnitureCatalogue_DevUtility/Dump.lua")
local shown
FurCDev.textbox = {
  SetText = function(_, text)
    shown = text
  end,
}
FurCDev.control = {
  SetHidden = function() end,
  BringWindowToTop = function() end,
  IsHidden = function()
    return true
  end,
}
FurCDev.DumpNames("quests")
assert(shown:find("quests = {", 1, true) and shown:find('[12] = "Höhle",', 1, true), shown)
FurC.EnsureDB = function() end
FurC.DB = { [120000] = { blueprint = 130000 } }
FurC.Utils = {
  GetItemLink = function(id)
    return "link:" .. id
  end,
  GetItemName = function(id)
    return id == 130000 and "Skizze: Stuhl" or "Stuhl"
  end,
}
FURNITURE_THEME_TYPE_ITERATION_BEGIN, FURNITURE_THEME_TYPE_ITERATION_END = 0, 2
function GetItemLinkRecipeCraftingSkillType(link)
  return link == "link:130000" and 6 or 0
end
local realGetString = GetString
function GetString(prefix, index)
  if prefix == "SI_TRADESKILLTYPE" then
    return index == 6 and "дом^m" or nil
  end
  if prefix == "SI_FURNITURETHEMETYPE" then
    return ({ [0] = "森^n", [1] = "", [2] = "дом^m" })[index]
  end
  return realGetString and realGetString(prefix, index) or ""
end
FurCDev.DumpAllNames(true)
local names = FurCDev_SavedVariables.names
assert(names.format == "furniture-names-v1" and names.locale == "en")
assert(names.houses[13] == "Дом" and names.quests[12] == "Höhle")
assert(names.achievements[11] == "Élan" and names.zones[1] == "森")
assert(names.skills[6] == "Дом" and names.skills[1] == nil)
assert(names.crafts[120000] == 6 and NonContiguousCount(names.crafts) == 1)
assert(names.categories[2] == "Дом" and names.categories[135] == nil)
assert(names.themes[0] == "森" and names.themes[1] == nil and names.themes[2] == "Дом")
assert(names.items[120000] == "Stuhl" and names.items[130000] == "Skizze: Stuhl")
print("Dashboard checks passed: formatted names, crate search, names dump and lifecycle-driven header.")
