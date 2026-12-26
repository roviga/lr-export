-- Export-Schleife: je Foto in einen Zwischenordner rendern, verschieben, protokollieren.
-- Mehrere Fotos laufen gleichzeitig. Die Aufgaben wechseln sich nur beim Warten ab.
local LrApplication = import "LrApplication"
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
-- So viele Fotos rendern gleichzeitig: wählbar, außerhalb der Grenzen wird gekappt.
local PARALLEL_MIN, PARALLEL_MAX, PARALLEL_DEFAULT = 3, 10, 5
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

local function render(photo, kind, tmp, bitDepth)
  local session = LrExportSession {
    photosToExport = { photo },
    exportSettings = Rules.exportSettings(kind, tmp, bitDepth),
  }
  local ok, pathOrMessage = false, "Lightroom hat nichts exportiert"
  for _, rendition in session:renditions() do
    ok, pathOrMessage = rendition:waitForRender()
  end
  return ok, pathOrMessage
end

-- Aktualisiert veraltete KI-Einstellungen, sonst hält Lightroom den Export mit einer Abfrage an.
-- Ältere Versionen kennen den Aufruf nicht. Scheitert er, läuft der Export wie ohne ihn.
local function updateAI(run, photo)
  if not photo.updateAISettings then return end
  while run.updatingAI do LrTasks.sleep(0.05) end
  run.updatingAI = true
  LrTasks.pcall(function()
    LrApplication.activeCatalog():withWriteAccessDo("KI-Einstellungen aktualisieren", function()
      photo:updateAISettings()
    end, { timeout = 30 })
  end)
  run.updatingAI = false
end

-- Der Verzeichnis-Iterator funktioniert nur in einer for-Schleife, die ganz durchläuft.
local function removeIfEmpty(dir)
  if not exists(dir) then return end
  local empty = true
  for _ in LrFileUtils.directoryEntries(dir) do empty = false end
  if empty then LrFileUtils.delete(dir) end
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

-- Legt die eigene frühere Exportdatei (bei RAW-Kopien samt .xmp) beiseite.
-- Liefert eine Funktion, die sie zurückholt, oder nil und den Grund.
local function setAside(run, entry, aside, sourcePath)
  local old = join(run.targetDir, entry.file)
  local candidates = { old }
  if entry.kind == "original" then
    local sidecar = old:gsub("%.[^%.\\/]*$", "") .. ".xmp"
    if sidecar ~= old then candidates[2] = sidecar end
  end

  local kept = {}
  local function restore()
    for _, item in ipairs(kept) do LrFileUtils.move(item.aside, item.original) end
  end

  LrFileUtils.createAllDirectories(aside)
  for _, path in ipairs(candidates) do
    -- Ein Original wird nie angefasst.
    if path:lower() ~= sourcePath:lower() and exists(path) then
      local destination = LrPathUtils.child(aside, LrPathUtils.leafName(path))
      local ok, reason = LrFileUtils.move(path, destination)
      if not ok then
        restore()
        return nil, "Alte Exportdatei lässt sich nicht ersetzen: " .. tostring(reason)
      end
      kept[#kept + 1] = { original = path, aside = destination }
    end
  end
  return restore
end

local function processPhoto(run, photo, job)
  local result, log = run.result, run.log
  local fileFormat = photo:getRawMetadata("fileFormat")
  if fileFormat == "VIDEO" then return end

  local path = photo:getRawMetadata("path")
  local name = LrPathUtils.leafName(path)
  job.name = name
  local settings
  if fileFormat == "RAW" or fileFormat == "DNG" then settings = photo:getDevelopSettings() end
  local kind = Rules.classify(fileFormat, name, settings)
  if kind == "unknown" then
    result.unknown[#result.unknown + 1] = { name = name, dir = LrPathUtils.parent(path) }
    return
  end

  local id = photo:getRawMetadata("uuid")
  local stamp = tostring(photo:getRawMetadata("lastEditTime"))
  local previous -- eigener früherer Export, der erneuert wird
  local done = log:get(id)
  if done and exists(join(run.targetDir, done.file)) then
    if done.stamp == stamp or not run.renewChanged then
      result.skipped = result.skipped + 1
      if done.stamp ~= stamp then result.changed = result.changed + 1 end
      return
    end
    previous = done
  end
  if kind == "original" then
    -- Virtuelle Kopien derselben Datei nacheinander, sonst entstünde die RAW-Kopie doppelt.
    while run.busy[path] do LrTasks.sleep(0.05) end
    run.busy[path], job.busy = true, path
    local copy = log:originalFor(path)
    if copy and exists(join(run.targetDir, copy.file)) then
      if copy.id ~= id then
        result.skipped = result.skipped + 1
        return
      end
      previous = copy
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
  job.tmp = tmp
  if exists(tmp) then LrFileUtils.delete(tmp) end
  LrFileUtils.createAllDirectories(tmp)
  if not exists(tmp) then return problem(run, name, "Zwischenordner lässt sich nicht anlegen") end

  if kind ~= "original" then
    updateAI(run, photo)
    -- Die Aktualisierung zählt als Änderung; ohne neuen Stand käme das Foto beim nächsten Lauf wieder.
    stamp = tostring(photo:getRawMetadata("lastEditTime"))
  end
  local ok, mainPath = render(photo, kind, tmp, run.bitDepth)
  if not ok then
    LrFileUtils.delete(tmp)
    return problem(run, name, tostring(mainPath))
  end

  -- Erst jetzt, nach erfolgreichem Rendern, die alte Datei derselben Art ersetzen.
  -- Eine andere Art (z. B. RAW-Kopie vor der Bearbeitung) bleibt erhalten.
  local aside, restore = tmp .. "-alt", function() end
  if previous and previous.kind == kind then
    local reason
    restore, reason = setAside(run, previous, aside, path)
    if not restore then
      LrFileUtils.delete(tmp)
      return problem(run, name, reason)
    end
  end

  local file, moved = store(run, tmp, mainPath, Naming.relativeDir(path, run.baseDir), Naming.stem(name, copyName))
  LrFileUtils.delete(tmp)
  if not file then
    restore()
    LrTasks.pcall(removeIfEmpty, aside)
    return problem(run, name, moved)
  end

  local added, err = log:add {
    id = id, file = file, kind = kind, stamp = stamp, source = path,
    exportedAt = os.date("%Y-%m-%d %H:%M:%S"),
  }
  if not added then
    undo(moved)
    restore()
    LrTasks.pcall(removeIfEmpty, aside)
    result.aborted = "Protokoll nicht schreibbar: " .. tostring(err)
    return
  end
  if exists(aside) then LrFileUtils.delete(aside) end
  result.exported[kind] = result.exported[kind] + 1
  if previous then result.renewed = result.renewed + 1 end
end

-- renewChanged: seit dem Export geänderte Fotos erneut exportieren (Standard: ja).
-- bitDepth: Farbtiefe der PNGs, 8 oder 16 (Standard: 16).
-- parallel: gleichzeitige Exporte, 3 bis 10 (Standard: 5).
function Runner.run(photos, targetDir, progress, baseDir, renewChanged, bitDepth, parallel)
  local result = Report.new()
  local log, err = ExportLog.open(LrPathUtils.child(targetDir, LOG_NAME))
  if not log then
    result.aborted = "Protokoll nicht lesbar: " .. tostring(err)
    return result
  end
  local run = { result = result, log = log, targetDir = targetDir, baseDir = baseDir,
    renewChanged = renewChanged ~= false, bitDepth = bitDepth, busy = {} }

  local total, taken, finished, active = #photos, 0, 0, 0
  local function showProgress()
    progress:setPortionComplete(finished, total)
    progress:setCaption(finished .. " von " .. total)
  end

  local function worker()
    while not result.aborted and taken < total do
      if progress:isCanceled() then
        result.canceled = true
        break
      end
      taken = taken + 1
      local photo, job = photos[taken], { name = "Foto " .. taken }
      local ok, message = LrTasks.pcall(processPhoto, run, photo, job)
      if not ok then
        result.failed[#result.failed + 1] = { name = job.name, reason = tostring(message) }
        if job.tmp then LrTasks.pcall(LrFileUtils.delete, job.tmp) end
      end
      if job.busy then run.busy[job.busy] = nil end
      finished = finished + 1
      showProgress()
    end
  end

  showProgress()
  local workers = math.max(PARALLEL_MIN, math.min(PARALLEL_MAX, math.floor(tonumber(parallel) or PARALLEL_DEFAULT)))
  for _ = 1, math.min(workers, total) do
    active = active + 1
    LrTasks.startAsyncTask(function()
      -- Auch bei einem unerwarteten Fehler abmelden, sonst wartet der Lauf ewig.
      local ok, message = LrTasks.pcall(worker)
      if not ok then result.aborted = tostring(message) end
      active = active - 1
    end)
  end
  while active > 0 do LrTasks.sleep(0.1) end

  -- Ein Fehler beim Aufräumen darf den Bericht nicht verschlucken.
  LrTasks.pcall(removeIfEmpty, LrPathUtils.child(targetDir, TMP_NAME))
  return result
end

return Runner
