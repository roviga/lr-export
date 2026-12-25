-- Export-Schleife: je Foto in einen Zwischenordner rendern, verschieben, protokollieren.
local LrExportSession = import "LrExportSession"
local LrFileUtils = import "LrFileUtils"
local LrPathUtils = import "LrPathUtils"
local LrTasks = import "LrTasks"

local Rules = require "Rules"
local Naming = require "Naming"
local ExportLog = require "ExportLog"
local Report = require "Report"

local Runner = {}

local LOG_NAME = "_lr-export-protokoll.tsv"
local TMP_NAME = "_lr-export-tmp"
-- Ein 16-Bit-PNG kann weit über 100 MB groß werden.
local MIN_FREE_BYTES = 500 * 1024 * 1024
local DISK_FULL = "Zu wenig freier Speicher im Zielordner (unter 500 MB)"

local function join(base, relative)
  for part in relative:gmatch("[^/]+") do base = LrPathUtils.child(base, part) end
  return base
end

local function exists(path)
  return LrFileUtils.exists(path) and true or false
end

-- Ist der freie Platz nicht ermittelbar, gilt er als ausreichend.
local function lowOnSpace(targetDir)
  local attributes = LrFileUtils.volumeAttributes(targetDir)
  local free = attributes and attributes.fileSystemFreeSize
  return free ~= nil and free < MIN_FREE_BYTES
end

-- Lässt sich im Zielordner noch 1 MB schreiben? Unterscheidet Zielproblem von Einzelfehler.
local function targetWritable(targetDir)
  local path = LrPathUtils.child(targetDir, "_lr-export-probe")
  local f = io.open(path, "wb")
  if not f then return false end
  local written = f:write(string.rep("x", 1024 * 1024))
  local closed = f:close()
  LrFileUtils.delete(path)
  return written and closed and true or false
end

local function problem(run, name, reason)
  run.result.failed[#run.result.failed + 1] = { name = name, reason = reason }
  if lowOnSpace(run.targetDir) then
    run.result.aborted = DISK_FULL
  elseif not targetWritable(run.targetDir) then
    run.result.aborted = "Zielordner nicht beschreibbar oder Datenträger voll (" .. reason .. ")"
  end
end

local function render(photo, kind, tmp)
  local session = LrExportSession {
    photosToExport = { photo },
    exportSettings = Rules.exportSettings(kind, tmp),
  }
  local ok, pathOrMessage = false, "Lightroom hat nichts exportiert"
  for _, rendition in session:renditions() do
    ok, pathOrMessage = rendition:waitForRender()
  end
  return ok, pathOrMessage
end

local function undo(moved)
  for _, path in ipairs(moved) do LrFileUtils.delete(path) end
end

-- Verschiebt alle erzeugten Dateien unter einem gemeinsamen freien Namen.
local function store(run, tmp, mainPath, relDir, stem)
  local produced, exts = {}, {}
  for path in LrFileUtils.files(tmp) do
    produced[#produced + 1] = path
    exts[#exts + 1] = LrPathUtils.extension(path)
  end
  local dir = join(run.targetDir, relDir)
  LrFileUtils.createAllDirectories(dir)
  if not exists(dir) then return nil, "Ordner lässt sich nicht anlegen: " .. dir end

  local free = Naming.freeStem(stem, exts, function(name)
    return exists(LrPathUtils.child(dir, name))
  end)
  local moved, mainFile = {}, nil
  for i, path in ipairs(produced) do
    local name = free .. "." .. exts[i]
    local destination = LrPathUtils.child(dir, name)
    local ok, reason = LrFileUtils.move(path, destination)
    if not ok then
      undo(moved)
      return nil, "Verschieben fehlgeschlagen: " .. tostring(reason)
    end
    moved[#moved + 1] = destination
    if path == mainPath then mainFile = name end
  end
  if not mainFile then
    undo(moved)
    return nil, "Exportdatei nicht gefunden"
  end
  return (relDir == "" and mainFile or relDir .. "/" .. mainFile), moved
end

local function processPhoto(run, photo)
  local result, log = run.result, run.log
  local fileFormat = photo:getRawMetadata("fileFormat")
  if fileFormat == "VIDEO" then return end

  local path = photo:getRawMetadata("path")
  local name = LrPathUtils.leafName(path)
  run.name = name
  local settings
  if fileFormat == "RAW" or fileFormat == "DNG" then settings = photo:getDevelopSettings() end
  local kind = Rules.classify(fileFormat, name, settings)
  if kind == "unknown" then
    result.unknown[#result.unknown + 1] = { name = name, dir = LrPathUtils.parent(path) }
    return
  end

  local id = photo:getRawMetadata("uuid")
  local stamp = tostring(photo:getRawMetadata("lastEditTime"))
  local done = log:get(id)
  if done and exists(join(run.targetDir, done.file)) then
    result.skipped = result.skipped + 1
    if done.stamp ~= stamp then result.changed = result.changed + 1 end
    return
  end
  if kind == "original" then
    local copy = log:originalFor(path)
    if copy and exists(join(run.targetDir, copy.file)) then
      result.skipped = result.skipped + 1
      return
    end
  end
  if not exists(path) then
    result.failed[#result.failed + 1] = { name = name, reason = "Original fehlt" }
    return
  end

  if lowOnSpace(run.targetDir) then
    result.aborted = DISK_FULL
    return
  end

  local copyName
  if photo:getRawMetadata("isVirtualCopy") then copyName = photo:getFormattedMetadata("copyName") end

  -- Eigener Zwischenordner je Foto; nur er wird geleert.
  local tmp = LrPathUtils.child(LrPathUtils.child(run.targetDir, TMP_NAME), id)
  run.tmp = tmp
  if exists(tmp) then LrFileUtils.delete(tmp) end
  LrFileUtils.createAllDirectories(tmp)
  if not exists(tmp) then return problem(run, name, "Zwischenordner lässt sich nicht anlegen") end

  local ok, mainPath = render(photo, kind, tmp)
  if not ok then
    LrFileUtils.delete(tmp)
    return problem(run, name, tostring(mainPath))
  end

  local file, moved = store(run, tmp, mainPath, Naming.relativeDir(path, run.baseDir), Naming.stem(name, copyName))
  LrFileUtils.delete(tmp)
  if not file then return problem(run, name, moved) end

  local added, err = log:add {
    id = id, file = file, kind = kind, stamp = stamp, source = path,
    exportedAt = os.date("%Y-%m-%d %H:%M:%S"),
  }
  if not added then
    undo(moved)
    result.aborted = "Protokoll nicht schreibbar: " .. tostring(err)
    return
  end
  result.exported[kind] = result.exported[kind] + 1
end

-- Der Verzeichnis-Iterator funktioniert nur in einer for-Schleife, die ganz durchläuft.
local function removeIfEmpty(dir)
  if not exists(dir) then return end
  local empty = true
  for _ in LrFileUtils.directoryEntries(dir) do empty = false end
  if empty then LrFileUtils.delete(dir) end
end

function Runner.run(photos, targetDir, progress, baseDir)
  local result = Report.new()
  local log, err = ExportLog.open(LrPathUtils.child(targetDir, LOG_NAME))
  if not log then
    result.aborted = "Protokoll nicht lesbar: " .. tostring(err)
    return result
  end
  local run = { result = result, log = log, targetDir = targetDir, baseDir = baseDir }

  for i, photo in ipairs(photos) do
    if progress:isCanceled() then
      result.canceled = true
      break
    end
    progress:setPortionComplete(i - 1, #photos)
    progress:setCaption(i .. " von " .. #photos)
    run.name, run.tmp = "Foto " .. i, nil
    local ok, message = LrTasks.pcall(processPhoto, run, photo)
    if not ok then
      result.failed[#result.failed + 1] = { name = run.name, reason = tostring(message) }
      if run.tmp then LrTasks.pcall(LrFileUtils.delete, run.tmp) end
    end
    if result.aborted then break end
  end

  -- Ein Fehler beim Aufräumen darf den Bericht nicht verschlucken.
  LrTasks.pcall(removeIfEmpty, LrPathUtils.child(targetDir, TMP_NAME))
  return result
end

return Runner
