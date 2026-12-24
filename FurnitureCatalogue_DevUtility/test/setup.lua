-- Shared test helper with some example data

if not Taneth then
  return
end

local Test = {}
FurCDev.Test = Test

-- Seed missing FurC.settings (because it might be empty in headless)
if not FurC.settings then
  FurC.settings = {}
end

FurC.settings.version = FurC.settings.version or 0
FurC.settings.emptyItemSources = FurC.settings.emptyItemSources or {}
FurC.CharacterName = FurC.CharacterName or "Eats-Your-Bugs"

local function count(t)
  return NonContiguousCount(t or {})
end

function Test.ensureDB()
  FurC.EnsureDB(true)
end

Test.ensureDB()

local dataset

--- Build once and return data set
function Test.dataset()
  if dataset then
    return dataset
  end

  Test.ensureDB()
  local api = LibFurnitureCatalogue.API
  local sources = api.GetSourceTypes()
  local DS = {}
  for _, id in ipairs(api.GetItemIds()) do
    local entry = api.GetEntry(id)
    DS.dbItem = DS.dbItem or id
    if entry.blueprint and entry.sources[sources.CRAFTING] then
      DS.craftable = id
    end
    if entry.sources[sources.LUXURY] then
      DS.luxItem = id
    end
    if DS.craftable and DS.luxItem then
      break
    end
  end
  assert(DS.dbItem, "catalogue is empty, scan did not run")

  dataset = DS
  return DS
end

--- itemlink for integer id in expected FurC format
function Test.link(id)
  assert(type(id) == "number", "Test.link needs an item id, got " .. tostring(id))
  return string.format("|H1:item:%d:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h", id)
end

function Test.singleLocation(name)
  local tagged = name:find("^", 1, true) and name or (name .. "^N")
  return zo_strformat("<<Al:1>>", tagged)
end

--- Count FurC.DB to check if scan ran at all
function Test.dbSize()
  return count(FurC.DB)
end

function Test.keySet(tbl)
  local set = {}
  for key in pairs(tbl) do
    set[key] = true
  end
  return set
end

function Test.nameSet(names)
  local set = {}
  for i = 1, #names do
    set[names[i]] = true
  end
  return set
end
