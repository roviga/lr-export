-- Zielordner und Dateinamen. Ohne Lightroom-Zugriff.
local Naming = {}

-- Ordner des Originals, Laufwerk bzw. Server als erste Ebene, "/" als Trenner.
function Naming.relativeDir(sourcePath)
  local parts = {}
  for part in sourcePath:gmatch("[^\\/]+") do
    parts[#parts + 1] = (part:gsub(":", ""))
  end
  parts[#parts] = nil -- Dateiname
  return table.concat(parts, "/")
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
