local N = require "Naming"
test("Laufwerk, Netzwerk, Umlaute", function()
  eq(N.relativeDir([[E:\Fotos\Österreich\a.nef]]), "E/Fotos/Österreich")
  eq(N.relativeDir([[\\nas\bilder\2025\a.jpg]]), "nas/bilder/2025")
  eq(N.relativeDir([[E:\a.jpg]]), "E")
end)
test("Stamm mit Kopiename", function()
  eq(N.stem("a.b.NEF"), "a.b")
  eq(N.stem("a.nef", ""), "a")
  eq(N.stem("a.nef", "s/w: hart*"), "a-s_w_ hart_")
end)
test("vorhandene Dateien werden nie überschrieben", function()
  local taken = { ["a.png"]=true, ["a-2.xmp"]=true }
  local f = function(n) return taken[n] == true end
  eq(N.freeStem("a", {"png"}, f), "a-2")
  eq(N.freeStem("a", {"nef","xmp"}, f), "a")
  eq(N.freeStem("a", {"png","xmp"}, f), "a-3")
end)
