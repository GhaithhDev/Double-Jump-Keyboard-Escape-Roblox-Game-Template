local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local DataManager = require(ServerScriptService.Server.Data.Manager)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local WinsConfig = require(ReplicatedStorage.Shared.Configs.WinsConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PressXpService = require(ServerScriptService.Server.PressXp.PressXpService)
local WinsMultiplierService = require(ServerScriptService.Server.WinsMultiplier.WinsMultiplierService)
local AdminService = require(ServerScriptService.Server.Admin.AdminService)

local TELEPORT_OFFSET = Vector3.new(0, 3, 0)
local DEBOUNCE_TIME = 1

local WinsService = {}

local debounce = {}

local function InitWinPart(part)
	local stage = WinsConfig.GetWinsForStage(part:GetAttribute("Stage"))
	if not stage then
		warn("Stage attribute is not set for ", part)
		return
	end

	local billboard = part:FindFirstChild("BillboardGui")
	local amountLabel = billboard and billboard:FindFirstChild("AmountofWins")
	if not amountLabel then
		warn("WinsService: missing BillboardGui.AmountofWins on ", part:GetFullName())
		return
	end

	amountLabel.Text = "+" .. NumberFormat.Format(stage) .. " Wins"
end

local function OnWinHitboxTouched(part, hit)
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then return end

	if debounce[player] then return end
	debounce[player] = true
	task.delay(DEBOUNCE_TIME, function()
		debounce[player] = nil
	end)

	local stage = part:GetAttribute("Stage")
	local winsAmount = WinsConfig.GetWinsForStage(stage)
	if not winsAmount then
		warn("WinsService: no WinsConfig entry for stage " .. tostring(stage))
		return
	end

	if WinsMultiplierService.HasDoubleWins(player) then
		winsAmount *= 2
	end

	-- Admin multiplier can be a non-whole number (arbitrary TextBox input),
	-- unlike the flat x2 above - floor to keep Wins a clean integer.
	winsAmount = math.floor(winsAmount * AdminService.GetWinsMultiplier())

	DataManager.Add(player, "Wins", winsAmount)
	PressXpService.RecheckEquippedOption(player)

	-- Reload the character instead of moving the existing one so leftover
	-- velocity (treadmill flings, long falls) doesn't carry over to spawn.
	-- Deferred because LoadCharacter destroys the body that fired Touched.
	task.defer(function()
		local spawner = workspace.Functional.PlayerSpawners:GetChildren()[1]
		if player.Character then
			player.Character:PivotTo(spawner.CFrame + TELEPORT_OFFSET)
		end
		--[[
		print("loding character")
		player:LoadCharacterAsync()
		local newCharacter = player.Character or player.CharacterAdded:Wait()
		print("loaded character")
		local rootPart = newCharacter:WaitForChild("HumanoidRootPart", 5)
		print("root loaded")
		if rootPart and spawner then
			newCharacter:PivotTo(spawner.CFrame + TELEPORT_OFFSET)
		end]]
	end)

	Net:RemoteEvent("WinAwarded"):FireClient(player)
end

function WinsService.Start()
	for _, part in CollectionService:GetTagged(Tags.WIN_PART) do
		local ok, err = pcall(InitWinPart, part)
		if not ok then
			warn("WinsService: failed to init win part ", part:GetFullName(), err)
		end

		part.Touched:Connect(function(hit)
			OnWinHitboxTouched(part, hit)
		end)
	end
end

return WinsService
