-- Zielordner und Dateinamen. Ohne Lightroom-Zugriff.
local Naming = {}

local function split(path)
  local parts = {}
  for part in path:gmatch("[^\\/]+") do
    parts[#parts + 1] = (part:gsub(":", ""))
  end
  return parts
end

-- Wie viele führende Ebenen der Basisordner abdeckt (0, wenn das Original nicht darin liegt).
-- Groß/Klein zählt wie bei Windows nicht.
local function baseDepth(parts, baseDir)
  local base = split(baseDir or "")
  for i, part in ipairs(base) do
    if not parts[i] or parts[i]:lower() ~= part:lower() then return 0 end
  end
  return #base
end

-- Ordner des Originals mit "/" als Trenner: unterhalb des Basisordners, sonst
-- vollständig mit Laufwerk bzw. Server als erster Ebene.
function Naming.relativeDir(sourcePath, baseDir)
  local parts = split(sourcePath)
  parts[#parts] = nil -- Dateiname
  return table.concat(parts, "/", baseDepth(parts, baseDir) + 1)
end

function Naming.stem(fileName, copyName)
  local stem = fileName:match("^(.+)%.[^%.]*$") or fileName
  if copyName and copyName ~= "" then
    stem = stem .. "-" .. copyName:gsub('[\\/:%*%?"<>|%c]', "_")
  end
  return stem
end

-- Eine Nummer gilt für alle Endungen gemeinsam (z. B. Bild und .xmp).
function Naming.freeStem(stem, exts, isTaken)
  local candidate, n = stem, 1
  while true do
    local free = true
    for _, ext in ipairs(exts) do
      if isTaken(candidate .. "." .. ext) then free = false break end
    end
    if free then return candidate end
    n = n + 1
    candidate = stem .. "-" .. n
  end
end

return Naming
