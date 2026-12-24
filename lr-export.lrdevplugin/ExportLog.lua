-- Protokoll: eine Zeile je Foto, sechs Felder durch Tab getrennt. Ohne Lightroom-Zugriff.
local ExportLog = {}

local FIELDS = { "id", "file", "kind", "stamp", "source", "exportedAt" }

local Log = {}
Log.__index = Log

local function remember(log, entry)
  log.byId[entry.id] = entry
  if entry.kind == "original" then log.originals[entry.source] = entry end
end

function ExportLog.open(path)
  local log = setmetatable({ path = path, byId = {}, originals = {}, needsNewline = false }, Log)
  local f = io.open(path, "rb")
  if not f then return log end -- noch kein Protokoll
  local text, err = f:read("*a")
  f:close()
  if not text then return nil, err end

  -- Nur vollständige Zeilen (mit Zeilenende) zählen.
  for line in text:gmatch("([^\n]*)\n") do
    local values = {}
    for value in (line:gsub("\r$", "") .. "\t"):gmatch("([^\t]*)\t") do
      values[#values + 1] = value
    end
    if #values == #FIELDS then
      local entry = {}
      for i, name in ipairs(FIELDS) do entry[name] = values[i] end
      remember(log, entry)
    end
  end
  log.needsNewline = text ~= "" and text:sub(-1) ~= "\n"
  return log
end

function Log:get(id)
  return self.byId[id]
end

function Log:originalFor(source)
  return self.originals[source]
end

function Log:add(entry)
  local values = {}
  for i, name in ipairs(FIELDS) do values[i] = tostring(entry[name]) end
  local f, err = io.open(self.path, "ab")
  if not f then return nil, err end
  local line = table.concat(values, "\t") .. "\n"
  if self.needsNewline then line = "\n" .. line end
  local ok, writeErr = f:write(line)
  local closed, closeErr = f:close()
  if not ok or not closed then return nil, writeErr or closeErr end
  self.needsNewline = false
  remember(self, entry)
  return true
end

return ExportLog
