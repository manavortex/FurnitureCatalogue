-- Run from the addon root: ../esolua/src/lua FurnitureCatalogue_DevUtility/test/headless_discovery.lua
local output, pending, messages = "", {}, {}
local known = {
  [100] = { version = 1 },
  [101] = {},
  [102] = { blueprint = 103 },
  [110] = { version = 1, blueprint = 107 },
  [108] = { version = 1 },
  -- A rumour known only by its blueprint, whose furnishing has no entry of its own
  [120] = { version = 1 },
}
local furniture = { [100] = true, [101] = true, [102] = true, [105] = true, [110] = true, [121] = true }
local recipes = { [103] = 102, [104] = 102, [106] = 100, [107] = 110, [108] = 102, [120] = 121 }
FurCDev = {
  textbox = {
    GetText = function()
      return output
    end,
    SetText = function(_, text)
      output = text
    end,
  },
  control = { SetHidden = function() end, BringWindowToTop = function() end },
  ShowWindow = function() end, -- GUI.lua's, loaded further down
  selectAllOutput = function() end,
  SelectTab = function() end,
  SetScanSummary = function(text)
    messages[#messages + 1] = text
  end,
  RegisterTab = function() end,
}
LibFurnitureCatalogue = {
  Internal = {},
  API = {
    IsReady = function()
      return true
    end,
    GetItemIds = function()
      local ids = {}
      for id in pairs(known) do
        ids[#ids + 1] = id
      end
      return ids
    end,
    GetEntry = function(id)
      local entry = known[id]
      if not entry then
        return
      end
      return { version = entry.version, blueprint = entry.blueprint, sources = { [entry.sources or 0] = true } }
    end,
    GetSourceTypes = function()
      return { IGNORED = 31 }
    end,
  },
  Internal = {
    DB = known,
    Build = {
      HasSource = function(sources, source)
        return sources == source
      end,
    },
  },
}
FurC = { Utils = {
  GetItemLink = function(id)
    return id
  end,
} }
SLASH_COMMANDS = {}
ITEMTYPE_FURNISHING = 1
LINK_STYLE_BRACKETS = 1
function d(text)
  messages[#messages + 1] = text
end
function zo_callLater(fn)
  pending[#pending + 1] = fn
end
function zo_strformat(_, text)
  return text
end
function GetCVar()
  return "en"
end
function GetAPIVersion()
  return 101051
end
function IsItemLinkPlaceableFurniture(id)
  return furniture[id] and id ~= 105
end
function GetItemLinkItemType(id)
  return furniture[id] and ITEMTYPE_FURNISHING or 0
end
function IsItemLinkFurnitureRecipe(id)
  return recipes[id] ~= nil
end
function GetItemLinkRecipeResultItemLink(id)
  return recipes[id]
end
function GetItemLinkItemId(id)
  return id
end
function GetItemLinkFurnitureDataId(id)
  return id
end
function GetFurnitureDataInfo()
  return 4, 5, 6
end
function GetItemLinkName(id)
  return furniture[id] and 'Chair "new" \\ test\nline\t' or ""
end
function GetItemLinkFunctionalQuality()
  return 3
end
function GetItemLinkIcon()
  return "/esoui/art/icons/chair.dds"
end
dofile("FurnitureCatalogue_DevUtility/Datamine.lua")
FurCDev.ScanFurniture(100, 400)
assert(#pending == 1, "scan must yield between bounded batches")
assert(output == "", "no partial output")
table.remove(pending, 1)()
local count = 0
for _ in output:gmatch('"format"') do
  count = count + 1
end
assert(count == 4, "runtime-only items and new recipes for known furnishings must be included")
assert(output:find('"id":101', 1, true))
assert(not output:find('"id":105', 1, true), "a furnishing by item type that cannot be placed is not written")
assert(not output:find('"blueprint":108', 1, true), "bundled rumour blueprint must be skipped")
assert(not output:find('"blueprint":107', 1, true), "bundled blueprint must be skipped")
assert(output:find('"blueprint":103', 1, true) and output:find('"blueprint":104', 1, true))
assert(not output:find('"record":{"id":102,"source"', 1, true), "recipe result must not also become a bare item")
assert(not output:find('"id":121', 1, true), "a catalogued blueprint also covers the furnishing it makes")
assert(
  known[101].version == nil and known[102].blueprint == 103 and known[102].version == nil,
  "discovery must not mutate DB"
)
assert(output:sub(-1) == "\n", "pages must end on a newline for consecutive pastes")
local previous = output
FurCDev.ScanFurniture(100, 900)
FurCDev.CancelDiscovery()
table.remove(pending, 1)()
assert(output == previous, "cancel must preserve previous output")
FurCDev.ScanFurniture(900, 100)
assert(output == previous and #pending == 0)
-- Force several pages and prove every JSONL line survives pagination.
GetItemLinkName = function()
  return string.rep("椅", 4500)
end
FurCDev.ScanFurniture(100, 110)
assert(#output < 24000)
local page1 = output
FurCDev.ShowDiscoveryPage(1)
assert(output ~= page1 and #output < 24000)
FurCDev.ShowDiscoveryPage(-1)
assert(output == page1)
-- Simulate the observed engine truncation: never leave malformed JSONL copyable.
local setText = FurCDev.textbox.SetText
FurCDev.textbox.SetText = function(_, text)
  output = text:sub(1, 100)
end
FurCDev.ShowDiscoveryPage()
assert(output == "" and messages[#messages] == "Datamine: output too large")
FurCDev.textbox.SetText = setText
FurCDev.ShowDiscoveryPage()
assert(output == page1, "full output remains available after a failed display")
-- Exclusions cover furnishing IDs, recipe IDs and results outside the range.
furniture[191611] = true
recipes[108] = 191611
recipes[109] = 101
known[109] = { version = 1, sources = 31 }
known[191611] = { version = 1, sources = 31 }
GetItemLinkName = function()
  return "Station"
end
FurCDev.ScanFurniture(108, 109)
assert(output == "", "ignored recipe and ignored recipe result must not be exported")
FurCDev.ScanFurniture(191611, 191611)
assert(output == "", "ignored furnishing must not be exported")
furniture[191611], recipes[108], recipes[109], known[109] = nil, nil, nil, nil
known[191611] = nil
-- The inventory menu must expose discovery even without a catalogue entry.
GetItemLinkName = function()
  return "New chair"
end
local menu = {}
SLOT_TYPE_ITEM, SLOT_TYPE_BANK_ITEM, SLOT_TYPE_GUILD_BANK_ITEM = 1, 2, 3
SLOT_TYPE_TRADING_HOUSE_POST_ITEM, SLOT_TYPE_STORE_BUY = 4, 5
function ZO_InventorySlot_GetType()
  return SLOT_TYPE_ITEM
end
function ZO_Inventory_GetBagAndIndex()
  return 1, 1
end
function GetItemLink()
  return 101
end
function AddCustomMenuItem(label, callback)
  menu[label] = callback
end
function ShowMenu() end
function FurCDev.textbox:TakeFocus() end
function FurCDev.textbox:SelectAll() end
function FurCDev.control:IsHidden()
  return false
end
dofile("FurnitureCatalogue_DevUtility/GUI.lua")
FurCDevControl_HandleInventoryContextMenu({})
table.remove(pending, 1)()
assert(menu["Add item to textbox"], "missing item must have a discovery action")
menu["Add item to textbox"]()
assert(output:find('"id":101', 1, true), "context action must produce discovery JSONL")
-- A catalogued item and a blueprint are added too, after what is already there, and only once.
local before = output
GetItemLink = function()
  return 100
end
FurCDevControl_HandleInventoryContextMenu({})
table.remove(pending, 1)()
menu["Add item to textbox"]()
assert(
  output:sub(1, #before) == before and output:find('"record":{"id":100,"source"', 1, true),
  "known item must append"
)
menu["Add item to textbox"]()
local _, lines = output:gsub("\n", "")
assert(lines == 2, "the same item must not be added twice")
FurCDev.AppendDiscovery(106)
assert(output:find('"record":{"id":100,"blueprint":106', 1, true), "a blueprint adds its furnishing with the blueprint")
-- Only a furnishing is ever written, whatever its name (seen: equipment 101051 written as a rumour)
assert(FurCDev.AppendDiscovery(150) == false and FurCDev.DiscoveryLine(150) == nil, "equipment must not be written")
-- A trader line: the discovery line plus one top-level offer, keyed by the library's currency vocabulary
CURT_MONEY, CURT_WRIT_VOUCHERS = 1, 4
local offerLine = FurCDev.DiscoveryLine(100, nil, FurCDev.Offer(0, CURT_WRIT_VOUCHERS, 800, 42))
assert(offerLine:find('^{"format":"furniture%-discovery%-v1",'))
assert(
  offerLine:sub(-#'},"offer":{"achievement":42,"amount":800,"currency":"WRIT_VOUCHERS"}}')
    == '},"offer":{"achievement":42,"amount":800,"currency":"WRIT_VOUCHERS"}}',
  "offer must be the last top-level key: " .. offerLine
)
assert(offerLine:find('"record":{"id":100,"source"', 1, true), "the record stays as it is")
local gold = FurCDev.Offer(1500, CURT_MONEY, 0, 0)
assert(gold.currency == "GOLD" and gold.amount == 1500 and gold.achievement == nil)
local none, reason = FurCDev.Offer(0, 999, 10)
assert(none == nil and reason == "currency", "a currency without a key gets no offer, not an invented key")
assert(FurCDev.Offer(0, nil, 0) == nil, "free entries have no offer")
assert(
  FurCDev.GateAchievementName("Benötigt die Errungenschaft „Sieger von Bal Sunnar“.") == "Sieger von Bal Sunnar"
)
assert(
  FurCDev.GateAchievementName("Requires Bal Sunnar Vanquisher Achievement to purchase.") == "Bal Sunnar Vanquisher"
)
assert(FurCDev.GateAchievementName("Requires Bal Sunnar Vanquisher to purchase.") == "Bal Sunnar Vanquisher")
assert(FurCDev.GateAchievementName("Not enough gold") == nil)
output = before

-- Build and exercise the actual Datamine controls, without chat commands.
local widgets = {}
local Widget = {}
Widget.__index = Widget
function Widget:SetText(text)
  self.text = text
end
function Widget:GetText()
  return self.text
end
function Widget:SetEnabled(value)
  self.enabled = value
end
function Widget:SetEditEnabled(value)
  self.editEnabled = value
end
function Widget:SetHandler(event, callback)
  self[event] = callback
end
function Widget:SetHidden(value)
  self.hidden = value
end
function Widget:SetAnchorFill() end
function Widget:SetAnchor() end
function Widget:SetDimensions() end
function Widget:SetFont() end
function Widget:SetMaxInputChars() end
function Widget:SelectAll()
  self.selected = true
end
function Widget:SetHorizontalAlignment() end
function Widget:SetHeight() end
local function widget(name)
  local w = setmetatable({}, Widget)
  widgets[name] = w
  return w
end
WINDOW_MANAGER = {
  CreateControl = function(_, name)
    return widget(name)
  end,
  CreateControlFromVirtual = function(_, name)
    return widget(name)
  end,
}
FurCDevControl_Achievements = {
  GetParent = function()
    return {}
  end,
}
FurCDev.BuildDiscoveryTab()
local function control(suffix)
  return widgets["FurCDevControl_Items_" .. suffix]
end
assert(control("Last"):GetText() == "300000")
control("First").OnFocusGained(control("First"))
assert(control("First").selected)
control("First"):SetText("150000")
control("Last"):SetText("100000")
control("Scan").OnClicked()
assert(control("First"):GetText() == "150000" and control("Last"):GetText() == "100000")
assert(#pending == 0 and control("Status").text:find("valid first and last", 1, true))
assert(control("Scan").enabled and not control("Cancel").enabled)
assert(not control("Previous").enabled and not control("Next").enabled)
control("First"):SetText("100")
control("Last"):SetText("400")
control("Scan").OnClicked()
assert(not control("Scan").enabled and control("Cancel").enabled)
assert(not control("First").editEnabled and not control("Last").editEnabled)
assert(control("Status").text:find("Scanning IDs", 1, true))
control("Cancel").OnClicked()
assert(not control("Cancel").enabled)
table.remove(pending, 1)()
assert(control("Scan").enabled and control("Status").text:find("cancelled", 1, true))
control("First"):SetText("not an ID")
control("Scan").OnClicked()
assert(control("Status").text:find("valid first and last", 1, true))
control("First"):SetText("100")
control("Last"):SetText("110")
GetItemLinkName = function()
  return string.rep("椅", 4500)
end
control("Scan").OnClicked()
assert(control("Page").text == "Page 1 / 4") -- one 4500-character line per page
assert(control("Next").enabled and not control("Previous").enabled)
local firstPage = output
control("Next").OnClicked()
assert(output ~= firstPage and control("Previous").enabled)
control("Previous").OnClicked()
assert(output == firstPage and not control("Previous").enabled)
assert(FurCDev.Dashboard.current == "datamine")
assert(SLASH_COMMANDS["/dumpfurniture"] == nil, "discovery has no slash command")

-- The retained dump writes reference metadata and taxonomy, not source exports.
FurC.DB = { [200001] = { blueprint = 200002 } }
FurC.EnsureDB = function() end
FurC.Utils.GetItemName = function()
  return "Meta chair"
end
LibFurnitureCatalogue.API.GetFurnitureCategories = function()
  return { [4] = { name = "Seating" } }
end
function NonContiguousCount(t)
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  return n
end
-- A request from the website lists ids, catalogued or not; a blueprint resolves to its furnishing
local saved, savedName = output, GetItemLinkName
function GetItemLinkName(id)
  return furniture[id] and "Chair" or ""
end
output = "100, 106\n999 100 101"
control("Request").OnClicked()
local _, requested = output:gsub("\n", "")
assert(requested == 3, "one line per distinct requested item")
assert(output:find('"record":{"id":100,"source"', 1, true), "a catalogued item is still emitted")
assert(output:find('"record":{"id":100,"blueprint":106', 1, true), "a requested blueprint names its furnishing")
assert(output:find('"record":{"id":101,', 1, true) and not output:find('"id":999', 1, true))
assert(control("Status").text:find("3 discoveries, 1 id", 1, true))
output = ""
control("Request").OnClicked()
assert(control("Status").text:find("Paste the requested item ids", 1, true))
-- Item list over discovery output must not read its numbers (apiVersion, cat, quality) as ids
output = FurCDev.DiscoveryLine(100) .. "\n"
local discoveryOutput = output
control("Request").OnClicked()
assert(output == discoveryOutput and control("Status").text:find("holds discovery output", 1, true))
-- Detect deleted: catalogued ids, blueprints and ignored ids the client has no name for, as a named plain list
known[130] = { version = 1, blueprint = 131 }
known[132] = { version = 1, sources = 31 }
known[133] = { version = 1, sources = 31 }
furniture[133] = true
function GetItemLinkName(id)
  return (furniture[id] or recipes[id] or id == 108) and "Chair" or ""
end
control("Missing").OnClicked()
assert(output == "furniture-missing-ids-v1\n130\n131\n132\n", "missing ids, sorted, under the list name: " .. output)
assert(control("Status").text:find("3 of 12 catalogued", 1, true), control("Status").text)
assert(control("Page").text == "Page 1 / 1")
-- the list is not a request: Item list must not ask the client for the ids it just reported missing
local missingOutput = output
control("Request").OnClicked()
assert(output == missingOutput and control("Status").text:find("not item ids", 1, true))
-- a blueprint the catalogue dropped from its item is still reported, from the generated data
LibFurnitureCatalogue.Internal.GeneratedDatabase = { blueprints = { [134] = 130 } }
control("Missing").OnClicked()
assert(output == "furniture-missing-ids-v1\n130\n131\n132\n134\n", "dropped blueprint is reported: " .. output)
LibFurnitureCatalogue.Internal.GeneratedDatabase = nil
control("Missing").OnClicked()
assert(output == missingOutput)
function GetItemLinkName()
  return "Chair"
end
control("Missing").OnClicked()
assert(output == "" and control("Status").text:find("0 of 12 catalogued", 1, true))
known[130], known[132], known[133], furniture[133] = nil, nil, nil, nil
local logged
FurC.Logger = {
  Info = function(_, fmt, ...)
    logged = fmt:format(...)
  end,
}
BAG_BACKPACK = 1
local slots = {}
for slot = 1, 300 do
  furniture[1000 + slot] = true
  slots[slot] = 1000 + slot
end
slots[301], slots[302] = 1001, 1002
function ZO_IterateBagSlots()
  local slot = 0
  return function()
    slot = slot + 1
    return slots[slot] and slot or nil
  end
end
function GetItemLink(_, slot)
  return slots[slot]
end
function GetItemLinkName(id)
  return furniture[id] and string.rep("Chair ", 40) or ""
end
FurCDev.AddAllFromBag()
local pageCount = tonumber(control("Page").text:match("Page 1 / (%d+)"))
assert(pageCount and pageCount > 1, "a full bag must span several pages: " .. tostring(control("Page").text))
local dumped, seenIds = 0, {}
for index = 1, pageCount do
  assert(#output < 24000, "every page fits one copy")
  for id in output:gmatch('"record":{"id":(%d+)') do
    assert(not seenIds[id], "furnishing " .. id .. " written twice")
    seenIds[id] = true
    dumped = dumped + 1
  end
  if index < pageCount then
    FurCDev.ShowDiscoveryPage(1)
  end
end
assert(dumped == 300, "every furnishing of the bag is on a page: " .. dumped)
assert(logged:find("300 furnishing(s) in the backpack, " .. pageCount .. " page(s)", 1, true), logged)
for slot = 1, 300 do
  furniture[1000 + slot] = nil
end
output, GetItemLinkName = saved, savedName

dofile("FurnitureCatalogue_DevUtility/Dump.lua")
FurCDev.BuildDumpTab()
assert(widgets["FurCDevControl_Dump_Metadump"] and widgets["FurCDevControl_Dump_Namesdump"])
assert(not widgets["FurCDevControl_Dump_Discoveritems"] and not widgets["FurCDevControl_Dump_Verbosedump"])
assert(not widgets["FurCDevControl_Dump_Allnamestofile"])
local reload = widgets["FurCDevControl_Dump_ReloadUI"]
assert(reload and reload.enabled == false, "nothing to write yet, so no reload")
FurCDev_SavedVariables = { verbose = "old export", probe = { "kept" } }
widgets["FurCDevControl_Dump_Metadump"].OnClicked()
assert(reload.enabled, "a dump waits for the reload that writes it")
assert(FurCDev_SavedVariables.probe[1] == "kept", "probe results collect across sessions")
-- a second dump in the same session adds its key instead of starting a new file
FurCDev_SavedVariables.names = { format = "furniture-names-v1" }
widgets["FurCDevControl_Dump_Metadump"].OnClicked()
assert(FurCDev_SavedVariables.names and FurCDev_SavedVariables.meta, "names and meta reach disk with one reload")
local meta = FurCDev_SavedVariables.meta
assert(meta.format == "furniture-meta-v1" and meta.locale == "en" and meta.apiVersion == 101051)
assert(meta.items[200001].blueprint == 200002 and meta.items[200001].name == "Meta chair")
assert(meta.items[200001].icon == "/esoui/art/icons/chair.dds" and meta.items[200001].cat == 4)
assert(meta.categories[4].name == "Seating" and FurCDev_SavedVariables.verbose == nil)

-- Emit real Lua-generated lines for the web contract check.
if arg[1] then
  local file = assert(io.open(arg[1], "w"))
  file:write(previous)
  file:close()
else
  io.write(previous)
end
