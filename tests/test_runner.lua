-- Runner gegen ein nachgebautes SDK: Dateien im Speicher, nur das Protokoll ist echt.
local files, dirs, renderError = {}, {}, {}
local freeSpace, renderThrows, renders = nil, {}, 0
local lastSettings

local function parent(p) return p:match("^(.*)\\[^\\]*$") end
local fake = {
  LrPathUtils = {
    child = function(a, b) return a .. "\\" .. b end,
    leafName = function(p) return p:match("[^\\]*$") end,
    parent = parent,
    extension = function(p) return p:match("%.([^%.\\]*)$") or "" end,
  },
  LrFileUtils = {
    exists = function(p)
      if files[p] then return "file" end
      if dirs[p] then return "directory" end
      return false
    end,
    createAllDirectories = function(p)
      while p and not dirs[p] do dirs[p] = true; p = parent(p) end
    end,
    move = function(a, b)
      if files[b] then return false, "existiert" end
      files[b], files[a] = files[a], nil
      return true
    end,
    delete = function(p)
      files[p], dirs[p] = nil, nil
      local handle = io.open(p)
      if handle then handle:close(); (realRemove or os.remove)(p) end
      for k in pairs(files) do if k:sub(1, #p + 1) == p .. "\\" then files[k] = nil end end
      return true
    end,
    files = function(dir)
      local list = {}
      for k in pairs(files) do if parent(k) == dir then list[#list + 1] = k end end
      table.sort(list)
      local i = 0
      return function() i = i + 1; return list[i] end
    end,
    directoryEntries = function(dir)
      local list = {}
      for _, set in ipairs{ files, dirs } do
        for k in pairs(set) do if parent(k) == dir then list[#list + 1] = k end end
      end
      local function step(state)
        state.i = state.i + 1
        return list[state.i]
      end
      return step, { i = 0 }
    end,
    volumeAttributes = function() return { fileSystemFreeSize = freeSpace or 10 ^ 12 } end,
  },
  LrTasks = { pcall = pcall },
  LrExportSession = function(args)
    local photo, s = args.photosToExport[1], args.exportSettings
    lastSettings = s
    return { renditions = function()
      local done
      return function()
        if done then return nil end
        done = true
        return 1, { waitForRender = function()
          renders = renders + 1
          if renderThrows[photo.uuid] then error("Absturz beim Rendern") end
          if renderError[photo.uuid] then return false, renderError[photo.uuid] end
          local name = photo.path:match("[^\\]*$")
          local stem = name:match("^(.+)%.")
          local ext = ({ JPEG = "jpg", PNG = "png" })[s.LR_format] or name:match("%.([^%.]*)$")
          local out = s.LR_export_destinationPathPrefix .. "\\" .. stem .. "." .. ext
          files[out] = photo.uuid
          if s.LR_format == "ORIGINAL" then
            files[s.LR_export_destinationPathPrefix .. "\\" .. stem .. ".xmp"] = photo.uuid
          end
          return true, out
        end }
      end
    end }
  end,
}
import = function(name) return assert(fake[name], name) end
local Runner = require "Runner"

local function photo(t)
  t.lastEditTime = t.lastEditTime or 1
  if not t.missing then files[t.path] = "original" end
  function t:getRawMetadata(k) return self[k] end
  function t:getFormattedMetadata(k) return self[k] end
  function t:getDevelopSettings() return self.develop or { ProcessVersion = "15.4" } end
  return t
end
local function raw(uuid, name, extra)
  local t = { uuid = uuid, path = [[E:\f\]] .. name, fileFormat = "RAW" }
  for k, v in pairs(extra or {}) do t[k] = v end
  return photo(t)
end
local progress = {
  isCanceled = function() return false end,
  setCaption = function() end,
  setPortionComplete = function() end,
}
local function newTarget()
  files, dirs, renderError = {}, {}, {}
  freeSpace, renderThrows, renders = nil, {}, 0
  local name = os.tmpname()
  if name:sub(1, 1) == "\\" then name = os.getenv("TEMP") .. name end
  os.remove(name)
  local target = name .. "d"
  assert(os.execute('mkdir "' .. target .. '"') == 0)
  dirs[target] = true
  return target
end
local edited = { develop = { ProcessVersion = "15.4", Exposure2012 = 1 } }

test("RAW-Kopie mit XMP, zweiter Lauf überspringt, Änderung wird gezählt", function()
  local t = newTarget()
  local p = raw("1", "a.nef")
  local r = Runner.run({ p }, t, progress)
  eq(r.exported.original, 1)
  eq(files[t .. [[\E\f\a.nef]]], "1"); eq(files[t .. [[\E\f\a.xmp]]], "1")
  eq(files[p.path], "original")
  eq(dirs[t .. [[\_lr-export-tmp]]], nil)
  r = Runner.run({ p }, t, progress)
  eq(r.skipped, 1); eq(r.changed, 0)
  p.lastEditTime = 2
  r = Runner.run({ p }, t, progress, nil, false)
  eq(r.skipped, 1); eq(r.changed, 1)
end)
test("gelöschte Exportdatei wird neu erzeugt", function()
  local t = newTarget()
  local p = raw("1", "a.nef", edited)
  Runner.run({ p }, t, progress)
  files[t .. [[\E\f\a.png]]] = nil
  eq(Runner.run({ p }, t, progress).exported.png, 1)
end)
test("gleicher Name wird nummeriert", function()
  local t = newTarget()
  local tif = photo{ uuid = "2", path = [[E:\f\a.tif]], fileFormat = "TIFF" }
  Runner.run({ raw("1", "a.nef", edited), tif }, t, progress)
  eq(files[t .. [[\E\f\a.png]]], "1"); eq(files[t .. [[\E\f\a-2.png]]], "2")
end)
test("eine RAW-Kopie je Datei, Video ignoriert, Unbekanntes gemeldet", function()
  local t = newTarget()
  local r = Runner.run({
    raw("1", "a.nef"), raw("2", "a.nef", { isVirtualCopy = true, copyName = "K" }),
    photo{ uuid = "3", path = [[E:\f\v.mp4]], fileFormat = "VIDEO" },
    photo{ uuid = "4", path = [[E:\f\x.psb]], fileFormat = "PSB" },
  }, t, progress)
  eq(r.exported.original, 1); eq(r.skipped, 1); eq(#r.failed, 0)
  eq(#r.unknown, 1); eq(r.unknown[1].name, "x.psb")
end)
test("Fehler eines Fotos bricht den Lauf nicht ab", function()
  local t = newTarget()
  renderError["2"] = "kaputt"
  local r = Runner.run({
    raw("1", "weg.nef", { missing = true }), raw("2", "b.nef"), raw("3", "c.nef"),
  }, t, progress)
  eq(#r.failed, 2); eq(r.failed[1].reason, "Original fehlt"); eq(r.failed[2].reason, "kaputt")
  eq(r.exported.original, 1); eq(r.aborted, nil)
end)
test("Abbruch vor dem nächsten Foto", function()
  local t = newTarget()
  local n = 0
  local stop = { isCanceled = function() n = n + 1; return n > 1 end,
    setCaption = function() end, setPortionComplete = function() end }
  local r = Runner.run({ raw("1", "a.nef"), raw("2", "b.nef") }, t, stop)
  eq(r.canceled, true); eq(r.exported.original, 1)
end)
test("Protokoll nicht schreibbar: Stopp, keine Datei bleibt liegen", function()
  files, dirs = {}, {}
  local t = [[Z:\gibt\es\nicht]]
  dirs[t] = true
  local r = Runner.run({ raw("1", "a.nef"), raw("2", "b.nef") }, t, progress)
  eq(r.aborted ~= nil, true); eq(r.exported.original, 0)
  eq(files[t .. [[\E\f\a.nef]]], nil); eq(files[t .. [[\E\f\b.nef]]], nil)
end)
test("wenig freier Platz: Stopp vor dem Rendern", function()
  local t = newTarget()
  freeSpace = 50 * 1024 * 1024
  local r = Runner.run({ raw("1", "a.nef"), raw("2", "b.nef") }, t, progress)
  eq(r.aborted ~= nil, true); eq(renders, 0); eq(r.exported.original, 0)
end)
test("Platte läuft beim Rendern voll: Stopp nach dem ersten Fehler", function()
  local t = newTarget()
  renderError["1"] = "Schreibfehler"
  local full = { isCanceled = function() return false end, setPortionComplete = function() end,
    setCaption = function() end }
  local r
  local attrs = fake.LrFileUtils.volumeAttributes
  fake.LrFileUtils.volumeAttributes = function()
    return { fileSystemFreeSize = renders > 0 and 1024 or 10 ^ 12 }
  end
  r = Runner.run({ raw("1", "a.nef"), raw("2", "b.nef") }, t, full)
  fake.LrFileUtils.volumeAttributes = attrs
  eq(r.aborted ~= nil, true); eq(renders, 1); eq(#r.failed, 1)
end)
test("Fehlerpfad kommt ohne os.remove aus", function()
  local t = newTarget()
  renderError["1"] = "kaputt"
  realRemove, os.remove = os.remove, nil
  local ok, r = pcall(Runner.run, { raw("1", "a.nef") }, t, progress)
  os.remove, realRemove = realRemove, nil
  eq(ok, true); eq(#r.failed, 1); eq(r.failed[1].reason, "kaputt")
  eq(io.open(t .. "\\_lr-export-probe"), nil)
end)
test("unerwarteter Fehler nennt den Dateinamen und räumt auf", function()
  local t = newTarget()
  renderThrows["1"] = true
  local r = Runner.run({ raw("1", "a.nef") }, t, progress)
  eq(r.failed[1].name, "a.nef")
  eq(dirs[t .. [[\_lr-export-tmp]]], nil)
end)
test("Export ohne Basispfad, auch beim zweiten Lauf", function()
  local t = newTarget()
  local p = raw("1", "a.nef", { path = [[E:\Fotos\2025\2025-12-31\a.nef]] })
  Runner.run({ p }, t, progress, [[E:\Fotos]])
  eq(files[t .. [[\2025\2025-12-31\a.nef]]], "1")
  eq(Runner.run({ p }, t, progress, [[E:\Fotos]]).skipped, 1)
end)
test("geändertes Foto ersetzt seine alte Exportdatei (Standard)", function()
  local t = newTarget()
  local p = raw("1", "a.nef", edited)
  Runner.run({ p }, t, progress)
  p.lastEditTime = 2
  files[t .. [[\E\f\a.png]]] = "alt"
  local r = Runner.run({ p }, t, progress)
  eq(r.renewed, 1); eq(r.skipped, 0); eq(r.exported.png, 1)
  eq(files[t .. [[\E\f\a.png]]], "1"); eq(files[t .. [[\E\f\a-2.png]]], nil)
  eq(dirs[t .. [[\_lr-export-tmp]]], nil)
  eq(Runner.run({ p }, t, progress).skipped, 1)
end)
test("geänderte RAW-Kopie wird samt XMP ersetzt", function()
  local t = newTarget()
  local p = raw("1", "a.nef")
  Runner.run({ p }, t, progress)
  p.lastEditTime = 2
  local r = Runner.run({ p }, t, progress)
  eq(r.renewed, 1); eq(files[t .. [[\E\f\a-2.nef]]], nil); eq(files[t .. [[\E\f\a.xmp]]], "1")
end)
test("neu bearbeitetes RAW: PNG kommt dazu, RAW-Kopie bleibt", function()
  local t = newTarget()
  local p = raw("1", "a.nef")
  Runner.run({ p }, t, progress)
  p.lastEditTime, p.develop = 2, edited.develop
  local r = Runner.run({ p }, t, progress)
  eq(r.exported.png, 1); eq(files[t .. [[\E\f\a.png]]], "1"); eq(files[t .. [[\E\f\a.nef]]], "1")
end)
test("scheitert der neue Export, bleibt die alte Datei", function()
  local t = newTarget()
  local p = raw("1", "a.nef", edited)
  Runner.run({ p }, t, progress)
  p.lastEditTime = 2
  renderError["1"] = "kaputt"
  local r = Runner.run({ p }, t, progress)
  eq(#r.failed, 1); eq(r.renewed, 0); eq(files[t .. [[\E\f\a.png]]], "1")
end)
test("scheitert das Verschieben, kommt die alte Datei zurück", function()
  local t = newTarget()
  local p = raw("1", "a.nef", edited)
  Runner.run({ p }, t, progress)
  p.lastEditTime = 2
  files[t .. [[\E\f\a.png]]] = "alt"
  local move = fake.LrFileUtils.move
  fake.LrFileUtils.move = function(a, b)
    if files[a] == "1" then return false, "gesperrt" end
    return move(a, b)
  end
  local r = Runner.run({ p }, t, progress)
  fake.LrFileUtils.move = move
  eq(#r.failed, 1); eq(files[t .. [[\E\f\a.png]]], "alt")
end)
test("PNG ist 16 Bit, auf Wunsch 8 Bit", function()
  local t = newTarget()
  Runner.run({ raw("1", "a.nef", edited) }, t, progress)
  eq(lastSettings.LR_export_bitDepth, 16)
  Runner.run({ raw("2", "b.nef", edited) }, t, progress, nil, true, 8)
  eq(lastSettings.LR_export_bitDepth, 8)
end)
