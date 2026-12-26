-- Renderdauer je Foto, zum Vergleichen von Einstellungen. Ohne Lightroom-Zugriff.
local Timing = {}

local HEADER = "Zeitpunkt\tSekunden\tArt\tBit\tErgebnis\tQuelle\n"

-- Hängt eine Zeile an. Lässt sich die Datei nicht öffnen, fehlt nur die Messung.
function Timing.append(path, entry)
  local f = io.open(path, "a")
  if not f then return end
  if f:seek("end") == 0 then f:write(HEADER) end
  -- Dezimalkomma, damit eine deutsche Tabellenkalkulation die Zahl erkennt.
  local seconds = string.format("%.1f", entry.seconds):gsub("%.", ",")
  f:write(table.concat({
    os.date("%Y-%m-%d %H:%M:%S"), seconds, entry.kind,
    entry.bitDepth and tostring(entry.bitDepth) or "",
    entry.ok and "ok" or "Fehler", entry.source,
  }, "\t"), "\n")
  f:close()
end

return Timing
