-- Lib/main boundary tests: lib must not read main state, main must not write lib DB directly
-- Headless test only, just to prevent the addons from touching each other in inappropriate ways

if not Taneth then
  return
end

Taneth("FurC:Lib", function()
  describe("lib/main boundary", function()
    -- the library tree may sit outside the add-on, see LFC_DIR in run_tests.sh
    local libRoot = FurCDev.libRoot or (FurCDev.repoRoot .. "/LibFurnitureCatalogue")

    local function readFile(rel, base)
      local fh = io.open((base or FurCDev.repoRoot) .. "/" .. rel, "r")
      if not fh then
        return nil
      end
      local content = fh:read("*a")
      fh:close()
      return content
    end

    -- manifest .lua entries, path-normalised, $(language) skipped
    local function manifestFiles(manifestRel, prefix, base)
      local files = {}
      local content = readFile(manifestRel, base) or ""
      for line in (content .. "\n"):gmatch("([^\n]*)\n") do
        local entry = line:gsub("\\", "/"):gsub("%s+$", "")
        local first = entry:sub(1, 1)
        if first ~= "#" and first ~= ";" and entry ~= "" and entry:sub(-4) == ".lua" and not entry:find("%$%(") then
          files[#files + 1] = prefix .. entry
        end
      end
      return files
    end

    -- blank out comments, keep line numbers intact
    local function stripComments(src)
      src = src:gsub("%-%-%[%[(.-)%]%]", function(body)
        return (body:gsub("[^\n]", ""))
      end)
      return src:gsub("%-%-[^\n]*", "")
    end

    -- blank out string literals, so a FurC.* name inside a message is not read as a touch.
    -- After stripComments, so an apostrophe in prose is already gone
    local function stripStrings(src)
      local blank = function(s)
        return string.rep(" ", #s)
      end
      return (src:gsub('"[^"\n]*"', blank):gsub("'[^'\n]*'", blank))
    end

    -- legacy FurC.*: symbols the lib may touch. Everything else on FurC belongs to the main addon and is bad touch.
    --  TODO: Shrink list as we migrate
    local LIB_OWNED = {
      -- runtime + namespaces
      DB = true,
      DBQuery = true,
      Constants = true,
      Utils = true,
      -- deprecated flat function aliases published by the lib
      GetItemLink = true,
      GetItemId = true,
      Find = true,
      GetIngredients = true,
      GetMats = true,
      GetItemDescription = true,
      Upsert = true,
      EnsureDB = true,
      RescanFiles = true,
      RebuildDB = true,
      -- data tables
      Recipes = true,
      RolisRecipes = true,
      FaustinaRecipes = true,
      Rolis = true,
      Faustina = true,
      FurnishingFolios = true,
      EventItems = true,
      MiscItemSources = true,
      CrownStore = true,
      Antiquities = true,
      Justice = true,
      Fishing = true,
      AchievementVendors = true,
      HomeGoodsFurnisher = true,
      LuxuryFurnisher = true,
      PVP = true,
      Rumours = true,
      RumourRecipes = true,
      RecipeSources = true,
      Books = true,
      BookCollections = true,
    }

    -- lib-owned names only the legacy file scan fills; the generated install never writes them
    local NOT_PRODUCED = {
      RecipeSources = true,
      Rumours = true,
    }

    it("every lib-owned FurC.* symbol exists after a DB build", function()
      FurCDev.Test.ensureDB()
      local missing, stale = {}, {}
      for name in pairs(LIB_OWNED) do
        if NOT_PRODUCED[name] then
          if FurC[name] ~= nil then
            stale[#stale + 1] = name
          end
        elseif FurC[name] == nil then
          missing[#missing + 1] = name
        end
      end
      table.sort(missing)
      table.sort(stale)
      assert.same({}, missing)
      assert.same({}, stale)
    end)

    local function isNamespaceBinding(line, file)
      if line:match("^%s*local%s+FurC%s*=%s*FurC%s*$") then
        return true
      end
      if file == "LibFurnitureCatalogue.lua" then
        -- string passed to rawget has already been stripped
        if
          line:match("^%s*local%s+FurC%s*=%s*rawget%(_G,%s*%)%s*or%s*{%s*}%s*$")
          or line:match("^%s*_G%.FurC%s*=%s*FurC%s*$")
        then
          return true
        end
      end
      -- Older library releases initialised namespace in several files
      return line:match("^%s*local%s+FurC%s*=%s*FurC%s*or%s*{%s*}%s*$") ~= nil
        or line:match("^%s*FurC%s*=%s*FurC%s*or%s*{%s*}%s*$") ~= nil
    end

    it("lib sources touch only lib-owned FurC.* symbols", function()
      if not (io and FurCDev.repoRoot) then
        return -- run test headless only
      end
      local violations, checked = {}, 0
      local libFiles = manifestFiles("LibFurnitureCatalogue.txt", "", libRoot)
      for _, rel in ipairs(libFiles) do
        local src = readFile(rel, libRoot)
        if src then
          checked = checked + 1
          local n = 0
          for line in (stripStrings(stripComments(src)) .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            -- Check the local FC alias against the same allowlist as the global FurC
            local normalized = line:gsub("%f[%w_]FC%f[^%w_]", "FurC")
            for suffix in normalized:gmatch("%f[%w_]FurC(%.?[%w_]*)") do
              local name = suffix:match("^%.([%w_]+)$")
              local ok = (name and LIB_OWNED[name]) or (suffix == "" and isNamespaceBinding(normalized, rel))
              if not ok then
                violations[#violations + 1] = rel .. ":" .. n .. ": " .. line:gsub("^%s+", "")
                break
              end
            end
          end
        end
      end
      assert.is_true(checked > 5)
      assert.same({}, violations)
    end)

    it("no main source writes the lib runtime DB directly", function()
      if not (io and FurCDev.repoRoot) then
        return -- run test headless only
      end
      local WRITE_PATTERNS = {
        "Internal%.DB[%w_]*%s*=[^=]", -- reassign DB table / bump revision
        "Internal%.DB%s*%[.-%]%s*=[^=]", -- write a DB slot
        "%f[%w]FurC%.DB%s*=[^=]", -- reassign the legacy alias (breaks table identity)
        "%f[%w]FurC%.DB%s*%[.-%]%s*=[^=]", -- write a DB slot through the alias
      }
      local violations, checked = {}, 0
      for _, rel in ipairs(manifestFiles("FurnitureCatalogue.txt", "")) do
        local src = readFile(rel)
        if src then
          checked = checked + 1
          local n = 0
          for line in (stripComments(src) .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            for _, pattern in ipairs(WRITE_PATTERNS) do
              if line:find(pattern) then
                violations[#violations + 1] = rel .. ":" .. n .. ": " .. line:gsub("^%s+", "")
                break
              end
            end
          end
        end
      end
      assert.is_true(checked > 5)
      assert.same({}, violations)
    end)

    local INTERNAL_REACH_BASELINE = {
      ["Filter.lua"] = true,
      -- takes the library's note resolver rather than keeping a second copy of the same switch
      ["Format.lua"] = true,
      ["SearchIndex.lua"] = true,
      ["Tooltip.lua"] = true,
    }

    it("no main source newly reaches into the lib internals", function()
      if not (io and FurCDev.repoRoot) then
        return -- run test headless only
      end
      local newcomers, checked = {}, 0
      for _, rel in ipairs(manifestFiles("FurnitureCatalogue.txt", "")) do
        local src = readFile(rel)
        if src then
          checked = checked + 1
          local code = stripComments(src)
          local reaches = code:find("%f[%w]LFC%.Internal%f[%W]")
            or code:find("%f[%w]LibFurnitureCatalogue%.Internal%f[%W]")
          if reaches and not INTERNAL_REACH_BASELINE[rel] then
            newcomers[#newcomers + 1] = rel
          end
        end
      end
      assert.is_true(checked > 5)
      assert.same({}, newcomers)
    end)

    local ALIAS_REACH_PATTERNS = {
      "%f[%w]FurC%.DBQuery%f[%W]",
      "%f[%w]FurC%.DB%f[%W]",
      "%f[%w]FurC%.Constants%f[%W]",
    }

    -- exceptions that are OK to use direct access
    local SANCTIONED_ALIAS_SITES = {
      { file = "Gui.lua", code = "local data = FurC.DB", count = 2 },
    }

    local ALIAS_REACH_BASELINE = {
      ["Chat.lua"] = true,
      ["Filter.lua"] = true,
      ["Internal.lua"] = true,
      ["Knowledge.lua"] = true,
      ["SearchIndex.lua"] = true,
    }

    -- we don't want to fall back to the old patterns again
    it("no main source newly reaches into the lib internals through a legacy alias", function()
      if not (io and FurCDev.repoRoot) then
        return -- run test headless only
      end
      local sanctioned, found = {}, {}
      for _, site in ipairs(SANCTIONED_ALIAS_SITES) do
        sanctioned[site.file .. ": " .. site.code] = site.count
        found[site.file .. ": " .. site.code] = 0
      end

      local newcomers, seen, checked = {}, {}, 0
      for _, rel in ipairs(manifestFiles("FurnitureCatalogue.txt", "")) do
        local src = readFile(rel)
        if src then
          checked = checked + 1
          local n = 0
          for line in (stripComments(src) .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            for _, pattern in ipairs(ALIAS_REACH_PATTERNS) do
              if line:find(pattern) then
                local code = line:gsub("^%s+", ""):gsub("%s+$", "")
                local site = rel .. ":" .. n .. ": " .. code
                local key = rel .. ": " .. code
                seen[site] = true
                if sanctioned[key] then
                  found[key] = found[key] + 1
                elseif not ALIAS_REACH_BASELINE[rel] then
                  newcomers[#newcomers + 1] = site
                end
                break
              end
            end
          end
        end
      end

      local miscounted = {}
      for key, want in pairs(sanctioned) do
        if found[key] ~= want then
          miscounted[#miscounted + 1] = ("%s (sanctioned %d, found %d)"):format(key, want, found[key])
        end
      end
      table.sort(miscounted)

      assert.is_true(checked > 5)
      assert.same({}, newcomers)
      assert.same({}, miscounted)
    end)

    -- The flat alias hands back the library's live row and an empty table on a miss, whereas the API lookup copies and answers nil (this is just a compatibility check for 3rd party AddOns, not for FC)
    it("no main source looks an item up through the flat alias", function()
      if not (io and FurCDev.repoRoot) then
        return -- run test headless only
      end
      local callers, checked = {}, 0
      for _, rel in ipairs(manifestFiles("FurnitureCatalogue.txt", "")) do
        local src = readFile(rel)
        if src then
          checked = checked + 1
          local n = 0
          for line in (stripComments(src) .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            if line:find("%f[%w]FurC%.Find%f[%W]") or line:find("%f[%w]DBQuery%.Find%f[%W]") then
              callers[#callers + 1] = rel .. ":" .. n .. ": " .. line:gsub("^%s+", "")
            end
          end
        end
      end
      assert.is_true(checked > 5)
      assert.same({}, callers)
    end)
  end)
end)
