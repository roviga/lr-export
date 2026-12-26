-- Eintrag unter „Exportieren nach“. Lightroom selbst rendert nichts: Das Format
-- hängt vom Foto ab, deshalb übernimmt der Runner den Export.
local LrDialogs = import "LrDialogs"
local LrPrefs = import "LrPrefs"
local LrView = import "LrView"

local Common = require "Common"

local provider = {}

provider.exportPresetFields = {
  { key = "sichernTargetDir", default = "" },
  { key = "sichernBaseDir", default = "" },
  { key = "sichernRenewChanged", default = true },
  { key = "sichernBitDepth", default = 16 },
  { key = "sichernParallel", default = 5 },
}

-- Diese Einstellungen bestimmen die Exportregeln, nicht das Fenster.
provider.hideSections = {
  "exportLocation", "fileNaming", "fileSettings", "imageSettings",
  "outputSharpening", "metadata", "video", "watermarking",
}

provider.canExportVideo = true -- Videos ignoriert der Runner ohne Meldung

local function validate(props)
  props.LR_cantExportBecause = Common.targetProblem(props.sichernTargetDir)
end

function provider.startDialog(props)
  local prefs = LrPrefs.prefsForPlugin()
  if props.sichernTargetDir == "" then props.sichernTargetDir = prefs.targetDir or "" end
  if props.sichernBaseDir == "" then props.sichernBaseDir = prefs.baseDir or "" end
  props:addObserver("sichernTargetDir", validate)
  validate(props)
end

function provider.sectionsForTopOfDialog(f, props)
  return {
    {
      title = Common.TITLE,
      f:column {
        bind_to_object = props,
        spacing = f:control_spacing(),
        Common.folderRow(f, props, "sichernTargetDir", "Zielordner"),
        Common.folderRow(f, props, "sichernBaseDir", Common.BASE_LABEL),
        f:push_button {
          title = "Basisordner leeren",
          action = function() props.sichernBaseDir = "" end,
        },
        f:checkbox { title = Common.RENEW_LABEL, value = LrView.bind "sichernRenewChanged" },
        Common.depthRow(f, "sichernBitDepth"),
        Common.parallelRow(f, "sichernParallel"),
      },
    },
  }
end

function provider.processRenderedPhotos(_, exportContext)
  local session = exportContext.exportSession
  local settings = exportContext.propertyTable

  local photos = {}
  for photo in session:photosToExport() do photos[#photos + 1] = photo end
  local progress = exportContext:configureProgress { title = Common.TITLE }
  for _, rendition in session:renditions() do rendition:skipRender() end

  local problem = Common.targetProblem(settings.sichernTargetDir)
  if problem then
    LrDialogs.message(Common.TITLE, problem, "warning")
    return
  end
  Common.runAndReport(photos, settings.sichernTargetDir, settings.sichernBaseDir,
    settings.sichernRenewChanged, settings.sichernBitDepth,
    settings.sichernParallel, progress)
end

return provider
