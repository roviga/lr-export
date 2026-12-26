-- Export-Anbieter gegen ein nachgebautes SDK; der Runner ist hier ersetzt.
local messages, runs = {}, {}
local folders = { ["E:\\Save"] = "directory" }
local fake = {
  LrDialogs = { message = function(_, text) messages[#messages + 1] = text end,
    runOpenPanel = function() end },
  LrFileUtils = { exists = function(p) return folders[p] or false end },
  LrPathUtils = { child = function(a, b) return a .. "\\" .. b end },
  LrPrefs = { prefsForPlugin = function() return { targetDir = "E:\\Save", baseDir = "E:\\Fotos" } end },
  LrView = { bind = function(key) return key end },
}
local previousImport, previousRunner = import, package.loaded.Runner
import = function(name) return assert(fake[name], name) end
local Report = require "Report"
package.loaded.Runner = { run = function(photos, targetDir, progress, baseDir, renew, bitDepth, parallel)
  runs[#runs + 1] = { photos = photos, targetDir = targetDir, baseDir = baseDir, renew = renew, bitDepth = bitDepth, parallel = parallel }
  return Report.new()
end }
package.loaded.Common = nil
local provider = dofile("lr-export.lrdevplugin/ExportProvider.lua")

local function context(settings)
  local skipped = 0
  local photos = { "a", "b" }
  local session = {
    photosToExport = function()
      local i = 0
      return function() i = i + 1; return photos[i] end
    end,
    renditions = function()
      local i = 0
      return function()
        i = i + 1
        if i > #photos then return nil end
        return i, { skipRender = function() skipped = skipped + 1 end }
      end
    end,
  }
  local progress = { done = function() end }
  return {
    exportSession = session, propertyTable = settings,
    configureProgress = function() return progress end,
  }, function() return skipped end
end

test("rendert nichts selbst und übergibt Fotos und Optionen an den Runner", function()
  local c, skipped = context{ sichernTargetDir = "E:\\Save", sichernBaseDir = "E:\\Fotos", sichernRenewChanged = true, sichernBitDepth = 8, sichernParallel = 6 }
  provider.processRenderedPhotos(nil, c)
  eq(skipped(), 2); eq(#runs, 1); eq(#runs[1].photos, 2)
  eq(runs[1].targetDir, "E:\\Save"); eq(runs[1].baseDir, "E:\\Fotos"); eq(runs[1].renew, true); eq(runs[1].bitDepth, 8); eq(runs[1].parallel, 6)
  eq(messages[#messages]:find("PNG: 0", 1, true) ~= nil, true)
end)
test("ohne gültigen Zielordner läuft nichts", function()
  local before = #runs
  local c, skipped = context{ sichernTargetDir = "E:\\weg" }
  provider.processRenderedPhotos(nil, c)
  eq(skipped(), 2); eq(#runs, before)
end)
test("Exportieren ist ohne Zielordner gesperrt, Ordner werden vorbelegt", function()
  local observers = {}
  local props = { sichernTargetDir = "", sichernBaseDir = "",
    addObserver = function(_, key, fn) observers[key] = fn end }
  provider.startDialog(props)
  eq(props.sichernTargetDir, "E:\\Save"); eq(props.sichernBaseDir, "E:\\Fotos")
  eq(props.LR_cantExportBecause, nil)
  props.sichernTargetDir = ""
  observers.sichernTargetDir(props)
  eq(props.LR_cantExportBecause ~= nil, true)
end)
test("PNG-Farbtiefe ist standardmäßig 16 Bit", function()
  for _, field in ipairs(provider.exportPresetFields) do
    if field.key == "sichernBitDepth" then eq(field.default, 16); return end
  end
  error("Feld fehlt")
end)
test("gleichzeitige Exporte stehen standardmäßig auf 5", function()
  for _, field in ipairs(provider.exportPresetFields) do
    if field.key == "sichernParallel" then eq(field.default, 5); return end
  end
  error("Feld fehlt")
end)
test("Häkchen für Geänderte ist standardmäßig an", function()
  for _, field in ipairs(provider.exportPresetFields) do
    if field.key == "sichernRenewChanged" then eq(field.default, true); return end
  end
  error("Feld fehlt")
end)

import, package.loaded.Runner, package.loaded.Common = previousImport, previousRunner, nil
