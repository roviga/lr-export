-- Texte für Abschlussbericht und Meldefenster. Ohne Lightroom-Zugriff.
local Report = {}

local MAX_FAILED = 20

function Report.new()
  return {
    exported = { jpeg = 0, png = 0, original = 0 },
    skipped = 0,
    changed = 0, -- Teilmenge von skipped
    renewed = 0, -- wegen Änderung neu exportiert
    failed = {},
    unknown = {},
    canceled = false,
    aborted = nil,
  }
end

function Report.summary(r)
  local lines = {}
  local function add(text) lines[#lines + 1] = text end
  if r.aborted then add("Gestoppt: " .. r.aborted) end
  if r.canceled then add("Abgebrochen. Ein neuer Start mit demselben Zielordner macht weiter.") end
  add("JPG: " .. r.exported.jpeg)
  add("PNG: " .. r.exported.png)
  add("RAW-Kopien: " .. r.exported.original)
  add("Wegen Änderung neu exportiert: " .. r.renewed)
  add("Übersprungen: " .. r.skipped)
  add("Seit Export geändert: " .. r.changed)
  add("Fehlgeschlagen: " .. #r.failed)
  for i = 1, math.min(#r.failed, MAX_FAILED) do
    add("  " .. r.failed[i].name .. ": " .. r.failed[i].reason)
  end
  if #r.failed > MAX_FAILED then add("  … und " .. (#r.failed - MAX_FAILED) .. " weitere") end
  return table.concat(lines, "\n")
end

-- Liefert Meldetext und, falls gekürzt, die vollständige Liste.
function Report.unknownMessage(r, limit)
  limit = limit or 20
  local n = #r.unknown
  if n == 0 then return nil end
  local all = {}
  for i, item in ipairs(r.unknown) do all[i] = item.name .. "  (" .. item.dir .. ")" end
  local shown = {}
  for i = 1, math.min(n, limit) do shown[i] = all[i] end
  local message = n .. " unbekannte Bilddatei(en), nicht exportiert:\n" .. table.concat(shown, "\n")
  if n <= limit then return message end
  return message .. "\n…", table.concat(all, "\n") .. "\n"
end

return Report
