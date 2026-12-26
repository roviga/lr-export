-- Menübefehl: Auswahl prüfen, Zielordner wählen, exportieren, berichten.
local LrApplication = import "LrApplication"
local LrBinding = import "LrBinding"
local LrDialogs = import "LrDialogs"
local LrFunctionContext = import "LrFunctionContext"
local LrPrefs = import "LrPrefs"
local LrProgressScope = import "LrProgressScope"
local LrView = import "LrView"

local Common = require "Common"

local TITLE = Common.TITLE

-- Liefert Zielordner, Basisordner ("" = keiner) „Geänderte erneut exportieren“,
-- PNG-Farbtiefe und Zahl gleichzeitiger Exporte oder nil.
local function askFolders(context, count)
  local prefs = LrPrefs.prefsForPlugin()
  local props = LrBinding.makePropertyTable(context)
  props.targetDir = prefs.targetDir or ""
  props.baseDir = prefs.baseDir or ""
  props.renewChanged = true
  props.bitDepth = 16
  props.parallel = prefs.parallel or 5
  local f = LrView.osFactory()
  local button = LrDialogs.presentModalDialog {
    title = TITLE,
    actionVerb = "Exportieren",
    cancelVerb = "Abbrechen",
    contents = f:column {
      bind_to_object = props,
      spacing = f:control_spacing(),
      f:static_text { title = count .. " ausgewählte Foto(s), Videos nicht mitgezählt" },
      Common.folderRow(f, props, "targetDir", "Zielordner"),
      Common.folderRow(f, props, "baseDir", Common.BASE_LABEL),
      f:push_button {
        title = "Basisordner leeren",
        action = function() props.baseDir = "" end,
      },
      f:checkbox {
        title = Common.RENEW_LABEL,
        value = LrView.bind "renewChanged",
      },
      Common.depthRow(f, "bitDepth"),
      Common.parallelRow(f, "parallel"),
    },
  }
  if button ~= "ok" then return nil end
  local problem = Common.targetProblem(props.targetDir)
  if problem then
    LrDialogs.message(TITLE, problem, "warning")
    return nil
  end
  prefs.targetDir = props.targetDir
  prefs.baseDir = props.baseDir
  prefs.parallel = props.parallel
  return props.targetDir, props.baseDir, props.renewChanged, props.bitDepth, props.parallel
end

LrFunctionContext.postAsyncTaskWithContext("lrExportMarked", function(context)
  LrDialogs.attachErrorDialogToFunctionContext(context)

  local catalog = LrApplication.activeCatalog()
  -- getTargetPhotos liefert ohne Auswahl alle Fotos, deshalb zuerst prüfen.
  if not catalog:getTargetPhoto() then
    LrDialogs.message(TITLE, "Bitte zuerst Fotos auswählen.", "info")
    return
  end
  local photos = catalog:getTargetPhotos()

  local count = 0
  for _, photo in ipairs(photos) do
    if photo:getRawMetadata("fileFormat") ~= "VIDEO" then count = count + 1 end
  end

  local targetDir, baseDir, renewChanged, bitDepth, parallel = askFolders(context, count)
  if not targetDir then return end

  local progress = LrProgressScope { title = TITLE, functionContext = context }
  progress:setCancelable(true)
  Common.runAndReport(photos, targetDir, baseDir, renewChanged, bitDepth, parallel, progress)
end)
