-- Runs PetAtlas' tests from the terminal, against a stand-in for the game client.
-- Usage, from the repository root: lua Tests/RunTests.lua [words of test names to run]
local root = arg and arg[0] and arg[0]:match("^(.*)/Tests/[^/]+$") or "."
package.path = root .. "/Tests/?.lua;" .. package.path

local Fake = require("FakeClient")
local wanted = { ... }

local suites = {}
--- Declares a group of tests: a table whose functions are the tests
local function suite(name)
  local tests = { name = name, order = {} }
  table.insert(suites, tests)
  return setmetatable({}, {
    __newindex = function(_, test, body)
      table.insert(tests.order, { name = test, body = body })
    end,
  })
end

local T = { root = root }
function T.equal(expected, actual, what)
  if expected ~= actual then
    error((what or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end
function T.truthy(value, what)
  if not value then
    error((what or "value") .. " should be true", 2)
  end
end
function T.falsy(value, what)
  if value then
    error((what or "value") .. " should be false, got " .. tostring(value), 2)
  end
end
function T.contains(text, part, what)
  if not tostring(text):find(part, 1, true) then
    error((what or "text") .. ": '" .. tostring(text) .. "' should contain '" .. part .. "'", 2)
  end
end

--- A fresh game with the addon loaded and initialized
--- @param player table? { class, level, zone }
--- @return table private
function T.start(player)
  Fake.Install(player)
  local private = Fake.LoadAddon(root)
  PetAtlas:OnInitialize()
  return private
end

for _, file in ipairs({ "AtlasTests", "WindowTests" }) do
  assert(loadfile(root .. "/Tests/" .. file .. ".lua"))(suite, T, Fake)
end

local passed, failed = 0, 0
for _, tests in ipairs(suites) do
  for _, test in ipairs(tests.order) do
    local name = tests.name .. "." .. test.name
    local run = #wanted == 0
    for _, word in ipairs(wanted) do
      run = run or name:lower():find(word:lower(), 1, true) ~= nil
    end
    if run then
      local ok, problem = xpcall(test.body, debug.traceback)
      setmetatable(_G, nil)
      if ok then
        passed = passed + 1
      else
        failed = failed + 1
        print("FAILED " .. name .. "\n  " .. tostring(problem):gsub("\n", "\n  "))
      end
    end
  end
end
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
