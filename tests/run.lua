-- Aufruf im Projektordner: luajit tests/run.lua
package.path = "lr-export.lrdevplugin/?.lua;" .. package.path

local passed, failed, current = 0, 0, nil

function eq(actual, expected)
  if actual ~= expected then
    error("erwartet " .. tostring(expected) .. ", erhalten " .. tostring(actual), 2)
  end
end

function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. current .. ": " .. name .. "\n  " .. tostring(err))
  end
end

for _, file in ipairs{ "test_rules", "test_naming", "test_log", "test_report", "test_runner", "test_provider", "test_info" } do
  local path = "tests/" .. file .. ".lua"
  local f = io.open(path)
  if f then
    f:close()
    current = file
    local ok, err = pcall(dofile, path)
    if not ok then
      failed = failed + 1
      print("FAIL " .. file .. ": " .. tostring(err))
    end
  end
end

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
