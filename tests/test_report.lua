local P = require "Report"
test("ohne Unbekannte kein Fenster", function() eq(P.unknownMessage(P.new()), nil) end)
test("lange Liste wird gekürzt", function()
  local r = P.new(); for i=1,25 do r.unknown[i] = {name="f"..i..".psb", dir="D"} end
  local msg, full = P.unknownMessage(r)
  eq(msg:find("25", 1, true) ~= nil, true); eq(msg:find("f21.psb", 1, true), nil)
  eq(full:find("f25.psb", 1, true) ~= nil, true)
end)
test("Bericht nennt alles", function()
  local r = P.new(); r.renewed=4; r.exported.png=3; r.skipped=2; r.changed=1; r.canceled=true
  r.failed[1] = {name="a.nef", reason="Original fehlt"}
  local s = P.summary(r)
  for _, t in ipairs{"JPG: 0", "PNG: 3", "RAW-Kopien: 0", "Übersprungen: 2", "Wegen Änderung neu exportiert: 4", "Seit Export geändert: 1",
      "a.nef: Original fehlt", "Abgebrochen"} do
    eq(s:find(t, 1, true) ~= nil, true)
  end
end)
test("Stopp-Grund steht vorne", function()
  local r = P.new(); r.aborted = "Datenträger voll"
  eq(P.summary(r):find("Gestoppt: Datenträger voll", 1, true), 1)
end)
