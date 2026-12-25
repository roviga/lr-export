-- Menübefehl: Auswahl prüfen, Zielordner wählen, exportieren, berichten.
local LrApplication = import "LrApplication"
local LrBinding = import "LrBinding"
local LrDialogs = import "LrDialogs"
local LrFileUtils = import "LrFileUtils"
local LrFunctionContext = import "LrFunctionContext"
local LrPathUtils = import "LrPathUtils"
local LrPrefs = import "LrPrefs"
local LrProgressScope = import "LrProgressScope"
local LrView = import "LrView"

local Report = require "Report"
local Runner = require "Runner"

local TITLE = "Bearbeitete Fotos sichern"

-- Zeile mit Pfad und Knopf, der einen Ordner in props[key] schreibt.
local function folderRow(f, props, key, label)
  return f:column {
    spacing = f:label_spacing(),
    f:static_text { title = label },
    f:static_text { title = LrView.bind(key), width_in_chars = 60, truncation = "middle" },
    f:push_button {
      title = "Ordner wählen …",
      action = function()
        local chosen = LrDialogs.runOpenPanel {
          title = label,
          canChooseFiles = false,
          canChooseDirectories = true,
          canCreateDirectories = true,
          allowsMultipleSelection = false,
        }
        if chosen then props[key] = chosen[1] end
      end,
    },
  }
end

-- Liefert Zielordner, Basisordner ("" = keiner) und „Geänderte erneut exportieren“ oder nil.
local function askFolders(context, count)
  local prefs = LrPrefs.prefsForPlugin()
  local props = LrBinding.makePropertyTable(context)
  props.targetDir = prefs.targetDir or ""
  props.baseDir = prefs.baseDir or ""
  props.renewChanged = true
  local f = LrView.osFactory()
  local button = LrDialogs.presentModalDialog {
    title = TITLE,
    actionVerb = "Exportieren",
    cancelVerb = "Abbrechen",
    contents = f:column {
      bind_to_object = props,
      spacing = f:control_spacing(),
      f:static_text { title = count .. " ausgewählte Foto(s), Videos nicht mitgezählt" },
      folderRow(f, props, "targetDir", "Zielordner"),
      folderRow(f, props, "baseDir", "Basisordner: dieser Teil des Pfads entfällt (z. B. E:\\Fotos)"),
      f:push_button {
        title = "Basisordner leeren",
        action = function() props.baseDir = "" end,
      },
      f:checkbox {
        title = "Seit dem letzten Export geänderte Fotos erneut exportieren (ersetzt die alte Exportdatei)",
        value = LrView.bind "renewChanged",
      },
    },
  }
  if button ~= "ok" then return nil end
  if props.targetDir == "" or LrFileUtils.exists(props.targetDir) ~= "directory" then
    LrDialogs.message(TITLE, "Bitte einen vorhandenen Zielordner wählen.", "warning")
    return nil
  end
  prefs.targetDir = props.targetDir
  prefs.baseDir = props.baseDir
  return props.targetDir, props.baseDir, props.renewChanged
end

local function showUnknown(result, targetDir)
  local message, full = Report.unknownMessage(result)
  if not message then return end
  if full then
    local path = LrPathUtils.child(targetDir, "_unbekannte-dateien.txt")
    local f = io.open(path, "w")
    if f then
      f:write(full)
      f:close()
      message = message .. "\n\nVollständige Liste: " .. path
    else
      message = message .. "\n\nDie vollständige Liste ließ sich nicht speichern."
    end
  end
  LrDialogs.message("Unbekannte Bilddateien", message, "warning")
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

  local targetDir, baseDir, renewChanged = askFolders(context, count)
  if not targetDir then return end

  local progress = LrProgressScope { title = TITLE, functionContext = context }
  progress:setCancelable(true)
  local result = Runner.run(photos, targetDir, progress, baseDir, renewChanged)
  progress:done()

  LrDialogs.message(TITLE, Report.summary(result), result.aborted and "critical" or "info")
  showUnknown(result, targetDir)
end)
