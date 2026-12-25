-- Angaben zum Plugin, wie sie der Zusatzmodul-Manager zeigt.
local dir = "lr-export.lrdevplugin/"

test("Zusatzmodul-Manager zeigt Autor und Projektseite", function()
  local info = dofile(dir .. "Info.lua")
  eq(info.LrPluginInfoUrl, "https://github.com/roviga/lr-export")
  eq(info.LrPluginInfoProvider, "PluginInfo.lua")
  local f = {
    row = function(_, t) return t end,
    static_text = function(_, t) return t end,
  }
  local section = dofile(dir .. info.LrPluginInfoProvider).sectionsForTopOfDialog(f)[1]
  eq(section[1][1].title, "Autor: Roland Brunner")
end)
