-- Main window: scroll-list data, sort index, row setup, loading state

FurC.SlotTemplate = "FurC_SlotTemplate"
FurC.KnowledgeFilter = "All (Accountwide)"
FurC.SearchString = ""
FurC.ScrollSortUp = true
local task = LibAsync:Create("FurnitureCatalogue_updateLineVisibility")
local otherTask = LibAsync:Create("FurnitureCatalogue_ToggleGui")

local LFC = LibFurnitureCatalogue
local api = LFC.API
local src = api.GetSourceTypes()
local getEntry = api.GetEntry
local getItemLink = api.GetItemLink
local getDBRevision = api.GetDBRevision
local sourceFormat = FurC.SourceFormat
local furcInternal = FurC.Internal

-- Right-click additive Source picks: session-only,
-- shared with Filter.lua's matchSourceDropdown() via FurC.AdditiveSources.
FurC.AdditiveSources = FurC.AdditiveSources or {}
local additiveSources = FurC.AdditiveSources
-- Same green LSM uses by default for expandable+selectable rows (LibScrollableMenu_Highlight_Green, 00ff00),
-- reused as the persistent (non-hover) label color for a right-click pick.
local ADDITIVE_SOURCE_COLOR = ZO_ColorDef:New("00ff00")
local ADDITIVE_SOURCE_ICON = "esoui/art/cadwell/check.dds"
local FAVE_ICON = zo_iconFormat("EsoUI/Art/Collections/Favorite_StarOnly.dds", 16, 16) .. " "
local LSM_DIVIDER = "-" -- LibScrollableMenu label as a separator

-- id -> the live GUI entry/item table for that Source tree node, so a rolled-up count
-- can be written into its label after the fact. Rebuilt fresh each createSourceDropdown()
-- call, since that clears and rebuilds the whole tree.
local entryById = {}

-- data.label is read as a plain string,
-- so a live count means literally rewriting the label text and refreshing.
local function refreshGroupLabel(id)
  local entry = entryById[id]
  if not entry or not entry.baseLabel then
    return
  end
  local count = FurC.GetAdditiveSourceCount(id)
  entry.label = count > 0 and (entry.baseLabel .. " (" .. count .. ")") or entry.baseLabel
end

-- Small tree (~8 grouping nodes) - cheaper and far more robust to just recompute every
-- group's label on every toggle than to track exactly which ancestors changed.
local function refreshAllGroupLabels()
  for _, groupId in ipairs(FurC.GetSourceGroupIds()) do
    refreshGroupLabel(groupId)
  end
end

local function refreshAncestorPanels(control, comboBox)
  local ancestor = control
  while ancestor do
    RefreshCustomScrollableMenu(ancestor, LSM_UPDATE_MODE_SUBMENU, comboBox)
    local owner = ancestor.m_owner
    ancestor = owner and owner.openingControl
  end
end

local function toggleAdditiveSource(id, control, comboBox)
  additiveSources[id] = not additiveSources[id] or nil
  refreshAllGroupLabels()
  RefreshCustomScrollableMenu(control, LSM_UPDATE_MODE_BOTH, comboBox)
  refreshAncestorPanels(control, comboBox)
  FurC.SetFilter()
  FurC.UpdateGui()
end

-- LCK char list can change, we might have to manually update list if they don't show up
function FurC.RefreshCharacterChoices()
  local dd = FurC.DropdownData
  local choices, tooltips = dd.ChoicesCharacter, dd.TooltipsCharacter
  for i = #choices, 1, -1 do
    choices[i] = nil
  end
  for i = #tooltips, 1, -1 do
    tooltips[i] = nil
  end
  choices[1] = GetString(SI_FURC_FILTER_CHAR_OFF)
  tooltips[1] = GetString(SI_FURC_FILTER_CHAR_OFF_TT)
  local names = (furcInternal.LCKAvailable() and furcInternal.GetCharacterNames()) or {}
  for _, name in ipairs(names) do
    choices[#choices + 1] = name
    tooltips[#tooltips + 1] = zo_strformat(GetString(SI_FURC_STRING_RECIPESFORCHAR), name)
  end
  return choices, tooltips
end

function FurC.CalculateMaxLines()
  if not FurCGui_Header then
    return
  end
  FurCGui_ListHolder:SetHeight(FurCGui:GetHeight() - FurCGui_Header:GetHeight())
  FurCGui_ListHolder.maxLines = math.floor((FurCGui_ListHolder:GetHeight()) / FurCGui_ListHolder.lines[1]:GetHeight())
  return FurCGui_ListHolder.maxLines
end

function FurC.CenterFilterBars()
  local bar2 = FurCGui_Header_Bar2
  if bar2 and FurC_QualityFilter and FurC_DropdownSource and FurC_DropdownVersion then
    local barW = bar2:GetWidth()
    local leftEdge = FurC_DropdownSource:GetRight() - bar2:GetLeft()
    local rightEdge = FurC_DropdownVersion:GetLeft() - bar2:GetLeft()
    local filterW = FurC_QualityFilter:GetWidth()
    if filterW == 0 then
      -- resizeToFitDescendents hasn't resolved yet; measure children directly
      local numChildren = FurC_QualityFilter:GetNumChildren()
      for i = 1, numChildren do
        filterW = filterW + FurC_QualityFilter:GetChild(i):GetWidth() + 4
      end
    end
    -- centre sandwiched between left+rigth ctrls
    local minX = leftEdge + 8
    local maxX = rightEdge - filterW - 8
    if maxX < minX then
      maxX = minX
    end
    local centerX = math.max(minX, math.min((barW - filterW) / 2, maxX))
    FurC_QualityFilter:ClearAnchors()
    -- anchor to the dropdown itself (not bar2) so LEFT's implicit vertical-center
    -- lines the icon row up with the dropdown's center, not bar2's taller box center
    local dropdownOffsetX = FurC_DropdownSource:GetLeft() - bar2:GetLeft()
    FurC_QualityFilter:SetAnchor(LEFT, FurC_DropdownSource, LEFT, centerX - dropdownOffsetX)
  end

  local bar3 = FurCGui_Header_Bar3
  if bar3 and FurC_TypeFilter and FurC_DropdownCharacter and FurC_SearchBox then
    local leftEdge = FurC_DropdownCharacter:GetRight() - bar3:GetLeft()
    local rightEdge = FurC_SearchBox:GetLeft() - bar3:GetLeft()
    local filterW = FurC_TypeFilter:GetWidth()
    if filterW == 0 then
      local numChildren = FurC_TypeFilter:GetNumChildren()
      for i = 1, numChildren do
        filterW = filterW + FurC_TypeFilter:GetChild(i):GetWidth() + 4
      end
    end
    local minX = leftEdge + 8
    local maxX = rightEdge - filterW - 8
    if maxX < minX then
      maxX = minX
    end
    local centerX = math.max(minX, math.min((bar3:GetWidth() - filterW) / 2, maxX))
    FurC_TypeFilter:ClearAnchors()
    FurC_TypeFilter:SetAnchor(LEFT, bar3, LEFT, centerX)
  end
end

-- matches maxLineCount on the Mats label in both slot templates
local MATS_MAX_LINES = 2

-- Prevent first line of a description from overlapping divider (it's offset when truncated). Instead it gets a box of exactly the lines it draws.
local function fitMats(line)
  local mats = line.mats
  mats:SetVerticalAlignment(TEXT_ALIGN_CENTER)
  mats:SetHeight(line:GetHeight())
  if mats:WasTruncated() then
    mats:SetVerticalAlignment(TEXT_ALIGN_TOP)
    mats:SetHeight(MATS_MAX_LINES * mats:GetFontHeight())
  end
end

local function updateLineVisibility()
  local listOpts = { dateFormat = FurC.GetDateFormat() }
  local selectedTypes = FurC.GetSelectedSourceTypes()

  local function fillLine(curLine, curData, lineIndex)
    if nil == curLine then
      return
    end

    local dataLines = FurCGui_ListHolder.dataLines
    local maxLines = FurCGui_ListHolder.maxLines

    local hidden = lineIndex > #dataLines or lineIndex > maxLines
    curLine:SetHidden(hidden)
    if nil == curData or curLine:IsHidden() then
      curLine.itemLink = ""
      curLine.itemId = 0
      curLine.blueprint = 0
      curLine.icon:SetTexture(nil)
      curLine.icon:SetAlpha(0)
      curLine.text:SetText("")
      curLine.mats:SetText("")
    else
      -- only the blueprint column needs the row, so the copy is not paid per redraw otherwise
      local recipeArray = FurC.showBlueprints and getEntry(curData.itemLink)
      if recipeArray and recipeArray.blueprint then
        curLine.itemLink = getItemLink(recipeArray.blueprint)
      else
        curLine.itemLink = curData.itemLink
      end
      curLine.itemId = curData.itemId
      curLine.blueprint = curData.blueprint
      curLine.icon:SetTexture(GetItemLinkIcon(curData.itemLink))
      curLine.icon:SetAlpha(1)
      local text = string.gsub(curData.itemLink, "H1", "H0")
      curLine.text:SetText(((FurC.IsFavoriteById(curData.itemId) and "* ") or "") .. text)
      local mats = sourceFormat.FormatListText(curData.itemId, curData, listOpts, selectedTypes)
      curLine.mats:SetText(mats)
      fitMats(curLine)
    end
  end

  local isEmpty = #FurCGui_ListHolder.dataLines == 0

  FurCGui_ListHolder:SetHidden(isEmpty)
  FurCGui_Empty:SetHidden(not isEmpty)

  if isEmpty then
    return
  end

  FurC.CalculateMaxLines()

  local function redrawList()
    local maxLines = FurCGui_ListHolder.maxLines
    local dataLines = FurCGui_ListHolder.dataLines

    local offset = FurCGui_ListHolder_Slider:GetValue()
    if offset > #dataLines then
      offset = 0
    end
    FurCGui_ListHolder_Slider:SetValue(offset)

    local curLine, curData

    for i = 1, FurCGui_ListHolder:GetNumChildren() do
      curLine = FurCGui_ListHolder.lines[i]
      curData = FurCGui_ListHolder.dataLines[offset + i]
      fillLine(curLine, curData, i)
    end
    FurCGui_ListHolder_Slider:SetMinMax(0, #dataLines)
  end

  if nil ~= task then
    task:Call(redrawList)
  else
    redrawList()
  end
end
FurC.UpdateLineVisibility = updateLineVisibility

function FurC.IsLoading(isBuffering)
  if not FurC.guiInitialized then
    return -- GUI not built yet
  end
  FurCGui_Wait:SetHidden(not isBuffering)

  local isEmpty = #FurCGui_ListHolder.dataLines == 0

  FurCGui_ListHolder:SetHidden(isBuffering or isEmpty)
  FurCGui_Empty:SetHidden(isBuffering or not isEmpty)
end

-- Sort index only once (not for each filter)
-- need to rebuild only when sort order changes or DB has itemchanges
local sortedIndex
local sortedIndexKey
local sortedRevision

-- Sorting 8.4k names costs ~370 ms, mostly for strcoll
-- TODO: revisit if performance sucks too much (numeric/hashed was not a good option because of locale byte order)
local function buildSortedIndex(sortName, sortUp)
  local data = FurC.DB
  local ids, vals = {}, {}
  for itemId, recipeArray in pairs(data) do
    ids[#ids + 1] = itemId
    if sortName == "itemName" then
      vals[itemId] = GetItemLinkName(getItemLink(itemId))
    else
      vals[itemId] = recipeArray[sortName]
    end
  end
  table.sort(ids, function(a, b)
    local va, vb = vals[a], vals[b]
    if nil == va then
      return false
    elseif nil == vb then
      return true
    elseif sortUp then
      return va > vb
    else
      return va < vb
    end
  end)
  return ids
end

local function ensureSortedIndex()
  local sortName, sortDirection = FurC.GetSortParams()
  sortName = sortName or "itemName"
  local sortUp = ((ZO_SORT_ORDER_UP and sortDirection == "up") or ZO_SORT_ORDER_DOWN)
  local key = tostring(sortName) .. "|" .. tostring(sortUp)
  local revision = getDBRevision()
  if sortedIndex and key == sortedIndexKey and sortedRevision == revision then
    return sortedIndex
  end
  sortedIndex = buildSortedIndex(sortName, sortUp)
  sortedIndexKey = key
  sortedRevision = revision
  return sortedIndex
end

---One row of the list: the stored row's fields plus what the list draws with
---@param itemId integer
---@param recipeArray FurCEntry stored row
---@param itemLink string
---@return table
local function buildDisplayRow(itemId, recipeArray, itemLink)
  local row = ZO_ShallowTableCopy(recipeArray)
  row.itemId = itemId
  row.itemLink = itemLink
  row.itemName = GetItemLinkName(itemLink)
  return row
end
FurC.BuildDisplayRow = buildDisplayRow

local function updateScrollDataLinesData()
  local dataLines = {}
  local data = FurC.DB
  local order = ensureSortedIndex()
  for i = 1, #order do
    local itemId = order[i]
    local recipeArray = data[itemId]
    if recipeArray and FurC.MatchFilter(itemId, recipeArray) then
      local itemLink = getItemLink(itemId)
      if itemLink then
        dataLines[#dataLines + 1] = buildDisplayRow(itemId, recipeArray, itemLink)
      end
    end
  end
  FurCGui_ListHolder.dataLines = dataLines
  FurC_RecipeCount:SetText(tostring(#dataLines))
end

local cachedDefaults
local function startLoading()
  FurC.LastFilter = cachedDefaults
  FurC.SetFilter(cachedDefaults, true)
end
local function stopLoading()
  FurC.IsLoading(false)
  updateLineVisibility()
end

function FurC.UpdateGui(useDefaults)
  if not FurC.guiInitialized or FurCGui:IsHidden() then
    return -- GUI not built yet, or hidden
  end
  FurC.EnsureDB() -- covers windows shown without FurnitureCatalogue_Toggle (benchmarks and stuff)
  cachedDefaults = useDefaults

  if nil ~= otherTask then
    otherTask:Call(startLoading):Then(updateScrollDataLinesData):Then(stopLoading)
  else
    startLoading()
    updateScrollDataLinesData()
    stopLoading()
  end
end

function FurC.UpdateInventoryScroll()
  FurCGui_ListHolder.dataOffset = FurCGui_ListHolder.dataOffset or 0
  FurCGui_ListHolder.dataOffset = math.max(FurCGui_ListHolder.dataOffset, 0)

  FurC.CalculateMaxLines()

  local total = #FurCGui_ListHolder.dataLines - FurCGui_ListHolder.maxLines
  if total > 0 then
    FurCGui_ListHolder_Slider:SetMinMax(0, total)
  end

  updateLineVisibility()
end

function FurC.SetLineHeight(applyTemplate)
  local curLine
  local size = FurC.GetFontSize()

  local nameFont =
    string.format("$(%s)|$(KB_%s)|soft-shadow-thin", (FurC.GetTinyUi() and "MEDIUM_FONT") or "BOLD_FONT", size)
  local matsFont = string.format("$(MEDIUM_FONT)|$(KB_%s)|soft-shadow-thin", size)

  local useTinyUi = FurC.GetTinyUi()
  local singleLineHeight = size + (useTinyUi and 8 or 20)
  local lineHeight = singleLineHeight + size -- +1 font-size worth of room for the wrapped 2nd description line

  for i = 1, #FurCGui_ListHolder.lines do
    curLine = FurCGui_ListHolder.lines[i]
    if applyTemplate then
      WINDOW_MANAGER:ApplyTemplateToControl(curLine, FurC.SlotTemplate)
    end

    curLine:GetNamedChild("Name"):SetFont(nameFont)
    curLine:GetNamedChild("Mats"):SetFont(matsFont)
    curLine:SetHeight(lineHeight)
    local btnHeight = (useTinyUi and 0 or lineHeight + 3)
    curLine:GetNamedChild("Button"):SetDimensions(btnHeight, btnHeight)
  end
  FurC.CalculateMaxLines()
end

function FurC.ApplyLineTemplate()
  local function resizeDropdowns(controlSize)
    local contRolist = {
      [1] = FurC_DropdownSource,
      [2] = FurC_DropdownCharacter,
      [3] = FurC_DropdownVersion,
      [4] = FurC_Search,
    }
    for _, control in pairs(contRolist) do
      control:SetWidth(controlSize)
    end
  end

  if FurC.GetTinyUi() then
    FurC.SlotTemplate = "FurC_SlotTemplateTiny"
    resizeDropdowns(230)
    FurCGui_Header_SortBar_Description:ClearAnchors()
    FurCGui_Header_SortBar_Description:SetAnchor(TOPLEFT, FurCGui_Header_SortBar_Name, TOPRIGHT, -82)
  else
    FurC.SlotTemplate = "FurC_SlotTemplate"
    resizeDropdowns(300)
    FurCGui_Header_SortBar_Description:ClearAnchors()
    FurCGui_Header_SortBar_Description:SetAnchor(TOPLEFT, FurCGui_Header_SortBar_Name, TOPRIGHT, 0)
  end

  FurC.SetLineHeight(true)

  local categoryBarWidth = FurC_CategoryFilter:GetWidth()
  local minWidth =
    math.max(2 * (FurC_DropdownCharacter:GetWidth()) + FurC_TypeFilter:GetWidth() + 40, categoryBarWidth + 60)
  local minHeight = 2 * FurCGui_Header:GetHeight()
  FurCGui:SetDimensionConstraints(minWidth, minHeight)

  if nil ~= task then
    task:Call(updateLineVisibility)
  else
    updateLineVisibility()
  end
end

local function createGui()
  local function createInventoryScroll()
    FurC.Logger:Debug("CreateInventoryScroll")

    local function createLine(i, predecessor)
      predecessor = predecessor or FurCGui_ListHolder

      ---@type Control
      local line = WINDOW_MANAGER:CreateControlFromVirtual("FurC_ListItem_" .. i, FurCGui_ListHolder, FurC.SlotTemplate)

      line.icon = line:GetNamedChild("Button"):GetNamedChild("Icon")
      line.text = line:GetNamedChild("Name")
      line.mats = line:GetNamedChild("Mats")

      line:SetHidden(false)
      line:SetMouseEnabled(true)

      if i == 1 then
        line:SetAnchor(TOPLEFT, FurCGui_ListHolder, TOPLEFT, 0, 4)
        line:SetAnchor(TOPRIGHT, FurCGui_ListHolder, TOPRIGHT, 0, 0)
      else
        line:SetAnchor(TOPLEFT, predecessor, BOTTOMLEFT, 0, 0)
        line:SetAnchor(TOPRIGHT, predecessor, BOTTOMRIGHT, 0, 0)
      end
      return line
    end

    FurCGui_ListHolder.dataOffset = 0
    FurCGui_ListHolder.maxLines = 60
    FurCGui_ListHolder.dataLines = {}
    FurCGui_ListHolder.lines = {}
    FurCGui_ListHolder.NameSort = FurCGui_Header_SortBar:GetNamedChild("_Name")
    FurCGui_ListHolder.NameSort.icon = FurCGui_ListHolder.NameSort:GetNamedChild("_Button")

    local predecessor
    for i = 1, FurCGui_ListHolder.maxLines do
      FurCGui_ListHolder.lines[i] = createLine(i, predecessor)
      predecessor = FurCGui_ListHolder.lines[i]
    end

    -- setup slider
    FurCGui_ListHolder_Slider:SetMinMax(0, #FurCGui_ListHolder.dataLines - FurCGui_ListHolder.maxLines)

    return FurCGui_ListHolder.lines
  end

  local function setupStaticTooltips()
    local function wire(control, stringId, reAnchor)
      control:SetHandler("OnMouseEnter", function(self)
        FurC.GuiShowTooltip(self, GetString(stringId), reAnchor)
      end)
      control:SetHandler("OnMouseExit", function(self)
        FurC.GuiHideTooltip(self)
      end)
    end

    wire(FurCGui_Header_Bar1_Feedback, SI_FURC_TOOLTIP_DONATE)
    wire(FurCGui_Header_Bar1_Settings, SI_FURC_TOOLTIP_SETTINGS)
    wire(FurCGui_Header_Bar1_Transfer, SI_FURC_LIST_TRANSFER)
    wire(FurC_RecipeCount, SI_FURC_TOOLTIP_RECIPE_COUNT)
    wire(FurCGui_Header_Bar1_Hide, SI_FURC_TOOLTIP_HIDE_WINDOW)
    wire(FurCGui_Header_Bar1_Reload, SI_FURC_TOOLTIP_RESCAN)
    wire(FurCGui_Header_Bar1_TemplateTiny, SI_FURC_TOOLTIP_TEMPLATE_TOGGLE)
    wire(FurCGui_Header_Bar1_TemplateLarge, SI_FURC_TOOLTIP_TEMPLATE_TOGGLE)
    wire(FurC_DropdownSource, SI_FURC_TOOLTIP_FILTER_SOURCE, true)
    wire(FurC_DropdownVersion, SI_FURC_TOOLTIP_FILTER_VERSION, true)
  end

  local function createQualityFilters()
    local buttons = {}
    local function createQualityFilter(name, quality, tooltip)
      local parent = FurC_QualityFilter

      local predecessor = buttons[#buttons] or parent
      local controlType = "FurC_QualityFilterButton"

      local button = WINDOW_MANAGER:CreateControlFromVirtual(parent:GetName() .. name, parent, controlType)
      local ctrlName = string.lower(name)
      button:SetNormalTexture(string.format("FurnitureCatalogue/textures/%s_up.dds", ctrlName))
      button:SetMouseOverTexture(string.format("FurnitureCatalogue/textures/%s_over.dds", ctrlName))
      button:SetPressedTexture(string.format("FurnitureCatalogue/textures/%s_down.dds", ctrlName))
      button.quality = quality
      button.tooltip = tooltip

      local otherAnchor = ((predecessor == parent) and LEFT) or RIGHT
      local xOffset = ((predecessor == parent) and 0) or 6
      button:SetAnchor(LEFT, predecessor, otherAnchor, xOffset)

      return button
    end

    buttons[1] = createQualityFilter("All", ITEM_FUNCTIONAL_QUALITY_TRASH, "All Items")
    buttons[2] = createQualityFilter("White", ITEM_FUNCTIONAL_QUALITY_NORMAL, "White quality")
    buttons[3] = createQualityFilter("Magic", ITEM_FUNCTIONAL_QUALITY_MAGIC, "Magic quality")
    buttons[4] = createQualityFilter("Arcane", ITEM_FUNCTIONAL_QUALITY_ARCANE, "Superior quality")
    buttons[5] = createQualityFilter("Artifact", ITEM_FUNCTIONAL_QUALITY_ARTIFACT, "Epic quality")
    buttons[6] = createQualityFilter("Legendary", ITEM_FUNCTIONAL_QUALITY_LEGENDARY, "Legendary quality")

    FurC.GuiElements.qualityButtons = buttons
  end

  local function createCraftingTypeFilters()
    local buttons = {}

    local function createCraftingTypeFilter(craftingType, textureName)
      local parent = FurC_TypeFilter
      local predecessor = buttons[#buttons] or parent

      local name = parent:GetName() .. "Button" .. tostring(craftingType)

      local button = WINDOW_MANAGER:CreateControlFromVirtual(name, parent, "FurC_CraftingTypeFilterButton")

      button:SetNormalTexture(string.format("%s%s", textureName, "_up.dds"))
      button:SetMouseOverTexture(string.format("%s%s", textureName, "_over.dds"))
      button:SetPressedTexture(string.format("%s%s", textureName, "_down.dds"))
      button.craftingType = craftingType
      button.tooltip = (craftingType > 0 and GetCraftingSkillName(craftingType))
        or GetString("SI_ITEMFILTERTYPE", ITEMFILTERTYPE_ALL)

      local otherAnchor = ((predecessor == parent) and TOPLEFT) or TOPRIGHT
      button:SetAnchor(TOPLEFT, predecessor, otherAnchor, 0)

      return button
    end

    buttons[CRAFTING_TYPE_INVALID] =
      createCraftingTypeFilter(CRAFTING_TYPE_INVALID, "esoui/art/inventory/inventory_tabicon_all")
    buttons[CRAFTING_TYPE_BLACKSMITHING] = createCraftingTypeFilter(
      CRAFTING_TYPE_BLACKSMITHING,
      "esoui/art/inventory/inventory_tabicon_craftbag_blacksmithing"
    )
    buttons[CRAFTING_TYPE_CLOTHIER] =
      createCraftingTypeFilter(CRAFTING_TYPE_CLOTHIER, "esoui/art/inventory/inventory_tabicon_craftbag_clothing")
    buttons[CRAFTING_TYPE_ENCHANTING] =
      createCraftingTypeFilter(CRAFTING_TYPE_ENCHANTING, "esoui/art/inventory/inventory_tabicon_craftbag_enchanting")
    buttons[CRAFTING_TYPE_ALCHEMY] =
      createCraftingTypeFilter(CRAFTING_TYPE_ALCHEMY, "esoui/art/inventory/inventory_tabicon_craftbag_alchemy")
    buttons[CRAFTING_TYPE_WOODWORKING] =
      createCraftingTypeFilter(CRAFTING_TYPE_WOODWORKING, "esoui/art/inventory/inventory_tabicon_craftbag_woodworking")
    buttons[CRAFTING_TYPE_JEWELRYCRAFTING] = createCraftingTypeFilter(
      CRAFTING_TYPE_JEWELRYCRAFTING,
      "esoui/art/inventory/inventory_tabicon_craftbag_jewelrycrafting"
    )
    buttons[CRAFTING_TYPE_PROVISIONING] = createCraftingTypeFilter(
      CRAFTING_TYPE_PROVISIONING,
      "esoui/art/inventory/inventory_tabicon_craftbag_provisioning"
    )

    FurC.GuiElements.craftingTypeFilters = buttons
  end

  local function createCategoryFilters()
    local buttons = {}
    local ordered = {} -- sequential list purely for left-to-right anchoring

    local function createCategoryFilter(categoryId, textureName, tooltipText)
      local parent = FurC_CategoryFilter
      local predecessor = ordered[#ordered] or parent

      local name = parent:GetName() .. "Button" .. tostring(categoryId)
      local button = WINDOW_MANAGER:CreateControlFromVirtual(name, parent, "FurC_CategoryFilterButton")

      button:SetNormalTexture(string.format("%s_up.dds", textureName))
      button:SetMouseOverTexture(string.format("%s_over.dds", textureName))
      button:SetPressedTexture(string.format("%s_down.dds", textureName))
      button.categoryId = categoryId
      button.tooltip = tooltipText

      local otherAnchor = ((predecessor == parent) and TOPLEFT) or TOPRIGHT
      button:SetAnchor(TOPLEFT, predecessor, otherAnchor, 4)

      buttons[categoryId] = button
      ordered[#ordered + 1] = button
      return button
    end

    local iconBase = "/esoui/art/treeicons/housing_indexicon_"

    -- categoryId 0 = "All" sentinel, must be first
    createCategoryFilter(
      0,
      "esoui/art/inventory/inventory_tabicon_all",
      GetString("SI_ITEMFILTERTYPE", ITEMFILTERTYPE_ALL)
    )

    createCategoryFilter(25, "/esoui/art/treeicons/collection_indexicon_assistants", "Services")
    createCategoryFilter(12, iconBase .. "conservatory", "Conservatory")
    createCategoryFilter(6, iconBase .. "courtyard", "Courtyard")
    createCategoryFilter(5, iconBase .. "dining", "Dining")
    createCategoryFilter(9, iconBase .. "gallery", "Gallery")
    createCategoryFilter(8, iconBase .. "hearth", "Hearth")
    createCategoryFilter(4, iconBase .. "library", "Library")
    createCategoryFilter(11, iconBase .. "shrine", "Lighting")
    createCategoryFilter(14, iconBase .. "misc", "Miscellaneous")
    createCategoryFilter(3, iconBase .. "parlor", "Parlor")
    createCategoryFilter(13, iconBase .. "structures", "Structures")
    createCategoryFilter(2, iconBase .. "suite", "Suite")
    createCategoryFilter(7, iconBase .. "undercroft", "Undercroft")
    createCategoryFilter(10, iconBase .. "workshop", "Workshop")

    FurC.GuiElements.categoryFilters = buttons
  end

  local function createInventoryDropdown(dropdownName)
    local controlName = string.format("%s%s", "FurC_Dropdown", dropdownName)
    local control = _G[controlName]
    local dropdownData = FurC.DropdownData
    local validChoices = dropdownData[string.format("%s%s", "Choices", dropdownName)]
    local choicesTooltips = dropdownData[string.format("%s%s", "Tooltips", dropdownName)]
    local comboBox

    control.comboBox = control.comboBox or ZO_ComboBox_ObjectFromContainer(control)
    comboBox = control.comboBox

    local function HideTooltip()
      ClearTooltip(InformationTooltip)
    end

    -- ZO_ComboBoxDropdown_Keyboard:OnMouseEnterEntry
    local function showEntryTooltip(entryControl, tooltipText)
      InitializeTooltip(InformationTooltip, entryControl, TOPRIGHT, -10, 0, TOPLEFT)
      SetTooltipText(InformationTooltip, tooltipText)
      InformationTooltipTopLevel:BringWindowToTop()
    end

    local function OnItemSelect(control, choiceText, somethingElse)
      local dropdownName = tostring(control.m_name):gsub("FurC_Dropdown", "")
      FurC.SetDropdownChoice(dropdownName, choiceText, somethingElse and somethingElse.furcId)
      HideTooltip()
      PlaySound(SOUNDS.POSITIVE_CLICK)
    end

    comboBox:SetSortsItems(false)

    if dropdownName == "Character" then
      validChoices = FurC.RefreshCharacterChoices()
    end

    comboBox:ClearItems()
    local craftingChildren = { [src.CRAFTING_KNOWN] = true, [src.CRAFTING_UNKNOWN] = true }
    local keys = FurC.GetDropdownOrder(dropdownName, validChoices)
    for _, key in ipairs(keys) do
      local val = validChoices[key]
      if not (dropdownName == "Source" and craftingChildren[key]) then
        local entry = comboBox:CreateItemEntry(val, OnItemSelect)
        entry.furcId = key
        local tooltipText = choicesTooltips and choicesTooltips[key]
        if tooltipText then
          comboBox:SetItemOnEnter(entry, function(entryControl)
            showEntryTooltip(entryControl, tooltipText)
          end)
          comboBox:SetItemOnExit(entry, HideTooltip)
        end
        comboBox:AddItem(entry)
        if val == FurC.GetDropdownChoiceTextual(dropdownName) then
          comboBox:SetSelectedItem(val)
        end
      end
    end

    if dropdownName == "Character" then
      local available = furcInternal.LCKAvailable()
      comboBox:SetEnabled(available)
      local hint = (available and SI_FURC_STRING_CHARACTER_USES_LCK) or SI_FURC_STRING_CHARACTER_NEEDS_LCK
      control:SetMouseEnabled(true)
      control:SetHandler("OnMouseEnter", function(self)
        InitializeTooltip(InformationTooltip, self, TOPRIGHT, -10, 0, TOPLEFT)
        SetTooltipText(InformationTooltip, GetString(hint))
      end)
      control:SetHandler("OnMouseExit", function()
        ClearTooltip(InformationTooltip)
      end)
    end

    return control
  end

  local function buildSourceEntries(nodes, choices, tooltips, selectSource)
    local entries = {}
    for _, node in ipairs(nodes) do
      local label = (node.id and choices[node.id]) or (node.stringId and GetString(node.stringId))
      if label then
        -- a list's label is its whole path
        local listInfo = node.id and FurC.GetListInfo(FurC.ListIdFromSource(node.id))
        local entry = {
          label = listInfo and listInfo.leaf or label,
          tooltip = node.id and tooltips[node.id],
        }
        if node.children then
          entry.entries = buildSourceEntries(node.children, choices, tooltips, selectSource)
        end
        -- a list's submenu holds its sublists and what can be done to it
        if listInfo then
          local listId = listInfo.id
          local actions = {
            {
              label = GetString(SI_FURC_LIST_RENAME),
              callback = function()
                FurC.PromptRenameList(listId)
              end,
            },
            {
              label = GetString(SI_FURC_LIST_TRANSFER),
              callback = function()
                FurC.OpenListTransfer(listId)
              end,
            },
            {
              label = GetString(SI_FURC_LIST_DELETE),
              callback = function()
                FurC.ConfirmDeleteList(listId)
              end,
            },
          }
          if listInfo.depth < 3 then
            table.insert(actions, 1, {
              label = GetString(SI_FURC_LIST_NEW_SUB),
              callback = function()
                FurC.PromptNewList(nil, listId)
              end,
            })
          end
          if entry.entries then
            entry.entries[#entry.entries + 1] = { label = LSM_DIVIDER }
          else
            entry.entries = {}
          end
          for _, action in ipairs(actions) do
            entry.entries[#entry.entries + 1] = action
          end
        end
        if node.id then
          local id = node.id
          entry.baseLabel = entry.label
          entryById[id] = entry
          entry.callback = function()
            selectSource(label, id)
          end
          if id ~= src.NONE then
            entry.contextMenuCallback = function(comboBox, control, data)
              toggleAdditiveSource(id, control, comboBox)
            end
            entry.color = function()
              return additiveSources[id] and ADDITIVE_SOURCE_COLOR or nil
            end
            entry.icon = function()
              return additiveSources[id] and ADDITIVE_SOURCE_ICON or nil
            end
          end
        end
        entries[#entries + 1] = entry
      end
    end
    return entries
  end

  local function createSourceDropdown()
    local control = FurC_DropdownSource
    local choices = FurC.DropdownData.ChoicesSource
    local tooltips = FurC.DropdownData.TooltipsSource

    control.comboBox = control.comboBox or ZO_ComboBox_ObjectFromContainer(control)
    local comboBox = control.comboBox

    if not control.LSMenuEnabled then
      AddCustomScrollableComboBoxDropdownMenu(control:GetParent(), control)
      control.LSMenuEnabled = true
    end

    local function selectSource(label, id)
      for extraId in pairs(additiveSources) do
        additiveSources[extraId] = nil
      end
      refreshAllGroupLabels()
      FurC.SetDropdownChoice("Source", label, id)
      FurC.UpdateDropdownChoice("Source")
      PlaySound(SOUNDS.POSITIVE_CLICK)
    end

    entryById = {}
    comboBox:SetSortsItems(false)
    comboBox:ClearItems()

    for _, node in ipairs(FurC.GetResolvedSourceTree()) do
      local label = (node.id and choices[node.id]) or (node.stringId and GetString(node.stringId))
      if label then
        local item = comboBox:CreateItemEntry(label, node.id and function()
          selectSource(label, node.id)
        end)
        item.furcId = node.id
        item.tooltip = node.id and tooltips[node.id]
        if node.id then
          local id = node.id
          item.baseLabel = label
          entryById[id] = item
          if id ~= src.NONE then
            item.contextMenuCallback = function(comboBox, control, data)
              toggleAdditiveSource(id, control, comboBox)
            end
            item.color = function()
              return additiveSources[id] and ADDITIVE_SOURCE_COLOR or nil
            end
            item.icon = function()
              return additiveSources[id] and ADDITIVE_SOURCE_ICON or nil
            end
          end
        end
        if node.children then
          item.entries = buildSourceEntries(node.children, choices, tooltips, selectSource)
        end
        if node.id == src.FAVE then
          -- "Lists" drawer holds Favorites first, then the lists
          local listEntries = item.entries or {}
          local fave = buildSourceEntries({ { id = src.FAVE } }, choices, tooltips, selectSource)[1]
          fave.label = FAVE_ICON .. label
          fave.baseLabel = fave.label
          fave.entries = {
            {
              label = GetString(SI_FURC_LIST_TRANSFER),
              callback = function()
                FurC.OpenListTransfer("faves")
              end,
            },
          }
          item = comboBox:CreateItemEntry(GetString(SI_FURC_LISTS))
          item.entries = { fave, { label = LSM_DIVIDER } }
          for _, entry in ipairs(listEntries) do
            item.entries[#item.entries + 1] = entry
          end
          if #listEntries > 0 then
            item.entries[#item.entries + 1] = { label = LSM_DIVIDER }
          end
          item.entries[#item.entries + 1] = {
            label = GetString(SI_FURC_LIST_NEW),
            callback = function()
              FurC.PromptNewList()
            end,
          }
          item.entries[#item.entries + 1] = {
            label = GetString(SI_FURC_LIST_TRANSFER),
            callback = function()
              FurC.OpenListTransfer()
            end,
          }
        end
        comboBox:AddItem(item)
        -- by id: a list may carry the label of a filter
        if item.furcId and item.furcId == FurC.GetDropdownChoice("Source") then
          comboBox:SetSelectedItem(label)
        end
      end
    end

    return control
  end

  createInventoryScroll()
  createQualityFilters()
  createCraftingTypeFilters()
  createCategoryFilters()
  createSourceDropdown()
  FurC.UpdateDropdownChoice("Source")
  createInventoryDropdown("Version")
  createInventoryDropdown("Character")
  setupStaticTooltips()
  FurC.RefreshCharacterDropdown = function()
    createInventoryDropdown("Character")
    -- LCK can finish scanning before LibAddonMenu creates the settings control
    local dropdown = rawget(_G, "FurC_DefaultCharDropdown")
    if dropdown then
      dropdown:UpdateChoices(FurC.DropdownData.ChoicesCharacter, nil, FurC.DropdownData.TooltipsCharacter)
    end
  end
  -- Lists.lua calls this whenever a list is created, renamed or deleted
  FurC.RefreshSourceDropdown = function()
    createSourceDropdown()
    FurC.UpdateDropdownChoice("Source")
  end
  FurC.ChangeTemplateFromButton(FurC.GetTinyUi())
  FurC.SetFontSize(FurC.GetFontSize())
  FurC.LoadFrameInfo()
  FurC.InitFilters()
  FurC.UpdateDropdowns()
end

function FurnitureCatalogue_Toggle()
  SCENE_MANAGER:ToggleTopLevel(FurCGui)
  if FurCGui:IsHidden() then
    return
  end

  FurC.EnsureDB()
  FurCGui_Empty:SetHidden(true)
  zo_callLater(function()
    FurC.UpdateGui(FurC.GetResetDropdownChoice())
  end, 500)
end

---Show the window with one source selected
---@param sourceId integer
function FurC.ShowSource(sourceId)
  if not FurC.guiInitialized then
    return
  end
  for extraId in pairs(additiveSources) do
    additiveSources[extraId] = nil
  end
  refreshAllGroupLabels()
  FurC.EnsureDB()
  SCENE_MANAGER:ShowTopLevel(FurCGui)
  FurCGui:BringWindowToTop()
  -- refreshes the list once the window shows
  FurC.SetDropdownChoice("Source", FurC.DropdownData.ChoicesSource[sourceId], sourceId)
  FurC.UpdateDropdownChoice("Source")
end

function FurnitureCatalogue_ToggleRecipeDisplay()
  FurC.showBlueprints = not FurC.showBlueprints
  local currentLine = moc()
  if not currentLine then
    return
  end
  FurC.GuiLineOnMouseExit(currentLine)
  updateLineVisibility()
  FurC.GuiLineOnMouseEnter(currentLine)
end

function FurC.InitGui()
  local control = FurCGui
  local settings = FurC.settings["gui"]
  FurC.GuiElements = {}
  if nil ~= control then
    control:SetHeight(settings.height)
    control:SetWidth(settings.width)
  end

  createGui()
  FurC.guiInitialized = true -- NOW it exists

  local slider = FurCGui_ListHolder_Slider
  slider:SetMinMax(1, #FurCGui_ListHolder.dataLines)

  FurC.UpdateGui(FurC.GetResetDropdownChoice())

  FurC_Label:GetNamedChild("_2"):SetText(GetString(SI_FURC_LABEL_ENTRIES))

  SCENE_MANAGER:RegisterTopLevel(FurCGui, false)
end
