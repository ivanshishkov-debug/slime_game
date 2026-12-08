--!strict
-- Запуск всех тестов из Tests/Specs. Только в Studio.
-- Спецификация: ModuleScript, возвращающий function(t: TestContext).

local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

type TestContext = {
	check: (name: string, condition: boolean, details: string?) -> (),
}

local SERVICES_TIMEOUT = 20
local serverFolder = game:GetService("ServerScriptService"):WaitForChild("Server")
local waited = 0
while not serverFolder:GetAttribute("ServicesReady") and waited < SERVICES_TIMEOUT do
	waited += task.wait(0.1)
end

local passed, failed = 0, 0

local function makeContext(suite: string): TestContext
	return {
		check = function(name: string, condition: boolean, details: string?)
			if condition then
				passed += 1
			else
				failed += 1
				warn(`[TEST FAIL] {suite} / {name}{if details then ": " .. details else ""}`)
			end
		end,
	}
end

local specs = script.Parent:WaitForChild("Specs"):GetChildren()
table.sort(specs, function(a, b)
	return a.Name < b.Name
end)

for _, spec in specs do
	if spec:IsA("ModuleScript") then
		local ok, err = pcall(function()
			local run = require(spec) :: (TestContext) -> ()
			run(makeContext(spec.Name))
		end)
		if not ok then
			failed += 1
			warn(`[TEST FAIL] {spec.Name} crashed: {err}`)
		end
	end
end

print(`[TEST] done: {passed} passed, {failed} failed`)
