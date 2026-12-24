local L = require "ExportLog"

local function tmpfile()
  local name = os.tmpname()
  if name:sub(1, 1) == "\\" then name = os.getenv("TEMP") .. name end
  os.remove(name)
  return name
end

local function writefile(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

local e = {id="1", file="E/x/a.png", kind="png", stamp="10", source=[[E:\x\a.nef]], exportedAt="2026-12-24"}
test("überlebt neues Öffnen", function()
  local p = tmpfile(); L.open(p):add(e)
  eq(L.open(p):get("1").file, "E/x/a.png")
end)
test("halbe Zeile wird ignoriert und nicht verlängert", function()
  local p = tmpfile(); writefile(p, "9\tkaputt")
  local log = L.open(p); eq(log:get("9"), nil); log:add(e)
  eq(L.open(p):get("1").kind, "png")
end)
test("halbe Zeile mit sechs Feldern zählt nicht", function()
  local p = tmpfile(); writefile(p, "9\ta\tpng\t1\ts\t2026-1")
  eq(L.open(p):get("9"), nil)
end)
test("RAW-Kopie je Originaldatei", function()
  local p = tmpfile(); local log = L.open(p)
  log:add{id="2", file="a.nef", kind="original", stamp="1", source="S", exportedAt="d"}
  eq(log:originalFor("S").id, "2"); eq(log:originalFor("T"), nil)
end)
test("nicht schreibbar meldet Fehler", function()
  local log = L.open("Z:/gibt/es/nicht/p.tsv"); eq(log:add(e), nil)
end)
