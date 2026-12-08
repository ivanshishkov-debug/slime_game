--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Guard = require(ReplicatedStorage.Shared.Util.Guard)

return function(t)
	local spec = {
		function(v)
			return Guard.string(v, 32)
		end,
		function(v)
			return Guard.integer(v, 1, 8)
		end,
	}

	t.check("valid args", (Net.validateArgs(spec, "abc", 3)))
	t.check("wrong type", not (Net.validateArgs(spec, 5, 3)))
	t.check("out of range", not (Net.validateArgs(spec, "abc", 9)))
	t.check("missing arg", not (Net.validateArgs(spec, "abc")))
	t.check("too many args", not (Net.validateArgs(spec, "abc", 3, "extra")))
	t.check("NaN rejected", not (Net.validateArgs(spec, "abc", 0 / 0)))

	print("[TEST] Net: 'rejected' warnings below are [expected]")
	local calls = 0
	local guarded = Net.guard("TestRemote", spec, { perSecond = 1, burst = 2 }, function(_player, name: string, slot: number)
		calls += 1
		return `{name}:{slot}`
	end, function()
		return "REJECTED"
	end)

	local fakePlayer = {}
	t.check("handler gets args", guarded(fakePlayer, "a", 1) == "a:1")
	t.check("invalid args rejected", guarded(fakePlayer, "a", "x") == "REJECTED")
	t.check("rate limit after burst", guarded(fakePlayer, "a", 1) == "REJECTED")
	t.check("handler call count", calls == 1, tostring(calls))
	t.check("other player unaffected", guarded({}, "b", 2) == "b:2")

	local ok = pcall(function()
		Net.fireAllClients("NoSuchRemote")
	end)
	t.check("unknown remote errors", not ok)
end
