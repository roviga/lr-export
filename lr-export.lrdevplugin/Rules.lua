-- Exportregeln. Ohne Lightroom-Zugriff, damit außerhalb testbar.
local Rules = {}

local SLIDERS = {
  "Exposure2012", "Contrast2012", "Highlights2012", "Shadows2012", "Whites2012", "Blacks2012",
  "Texture", "Clarity2012", "Dehaze", "Vibrance", "Saturation",
}

local BY_EXTENSION = {
  jpg = "jpeg", jpeg = "jpeg", heic = "jpeg", heif = "jpeg",
  tif = "png", tiff = "png", psd = "png", png = "png",
}

function Rules.isEdited(settings)
  -- Vor Prozessversion 2012 (6.7) heißen die Regler anders: sicherheitshalber bearbeitet.
  local version = tonumber(settings.ProcessVersion)
  if version and version < 6.7 then return true end
  for _, key in ipairs(SLIDERS) do
    local value = tonumber(settings[key])
    if value and value ~= 0 then return true end
  end
  return false
end

-- Ergebnis: "jpeg", "png", "original", "unknown" oder nil (ignorieren).
function Rules.classify(fileFormat, fileName, settings)
  if fileFormat == "VIDEO" then return nil end
  if fileFormat == "RAW" or fileFormat == "DNG" then
    return Rules.isEdited(settings or {}) and "png" or "original"
  end
  local ext = (fileName:match("%.([^%.\\/]*)$") or ""):lower()
  return BY_EXTENSION[ext] or "unknown"
end

function Rules.exportSettings(kind, tmpDir, bitDepth)
  local s = {
    LR_export_destinationType = "specificFolder",
    LR_export_destinationPathPrefix = tmpDir,
    LR_export_useSubfolder = false,
    LR_collisionHandling = "overwrite",
    LR_renamingTokensOn = false,
    LR_reimportExportedPhoto = false,
    LR_includeVideoFiles = false,
    LR_minimizeEmbeddedMetadata = false,
    LR_embeddedMetadataOption = "all",
    LR_metadata_keywordOptions = "lightroomHierarchical",
    LR_removeLocationMetadata = false,
    LR_removeFaceMetadata = false,
    LR_size_doConstrain = false,
    LR_outputSharpeningOn = false,
    LR_useWatermark = false,
    LR_export_postProcessing = "doNothing", -- sonst öffnet sich evtl. je Foto der Explorer
    LR_includeFaceTagsInIptc = true,        -- Personen mit exportieren
    LR_enableHDRDisplay = false,
  }
  if kind == "jpeg" then
    s.LR_format = "JPEG"
    s.LR_jpeg_quality = 1
    s.LR_jpeg_useLimitSize = false
    s.LR_export_colorSpace = "sRGB"
    s.LR_extensionCase = "lowercase"
  elseif kind == "png" then
    s.LR_format = "PNG"
    s.LR_export_bitDepth = bitDepth == 8 and 8 or 16
    s.LR_export_colorSpace = "AdobeRGB"
    s.LR_extensionCase = "lowercase"
  else
    s.LR_format = "ORIGINAL"
  end
  return s
end

return Rules
