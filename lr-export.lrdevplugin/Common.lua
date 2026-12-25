-- Gemeinsames für Menübefehl und Export-Fenster: Ordnerwahl, Lauf und Bericht.
local LrDialogs = import "LrDialogs"
local LrFileUtils = import "LrFileUtils"
local LrPathUtils = import "LrPathUtils"
local LrView = import "LrView"

local Report = require "Report"
local Runner = require "Runner"

local Common = {}

Common.TITLE = "Bearbeitete Fotos sichern"
Common.BASE_LABEL = "Basisordner: dieser Teil des Pfads entfällt (z. B. E:\\Fotos)"
Common.RENEW_LABEL = "Seit dem letzten Export geänderte Fotos erneut exportieren (ersetzt die alte Exportdatei)"
Common.DEPTH_LABEL = "PNG-Farbtiefe:"

-- Liefert eine Meldung, wenn der Zielordner nicht taugt, sonst nil.
function Common.targetProblem(targetDir)
  if not targetDir or targetDir == "" or LrFileUtils.exists(targetDir) ~= "directory" then
    return "Bitte einen vorhandenen Zielordner wählen."
  end
end

-- Zeile mit Pfad und Knopf, der einen Ordner in props[key] schreibt.
function Common.folderRow(f, props, key, label)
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

function Common.depthRow(f, key)
  return f:row {
    f:static_text { title = Common.DEPTH_LABEL },
    f:popup_menu {
      value = LrView.bind(key),
      items = {
        { title = "16 Bit", value = 16 },
        { title = "8 Bit (kleinere Dateien)", value = 8 },
      },
    },
  }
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

function Common.runAndReport(photos, targetDir, baseDir, renewChanged, bitDepth, progress)
  local result = Runner.run(photos, targetDir, progress, baseDir, renewChanged, bitDepth)
  progress:done()
  LrDialogs.message(Common.TITLE, Report.summary(result), result.aborted and "critical" or "info")
  showUnknown(result, targetDir)
end

return Common
