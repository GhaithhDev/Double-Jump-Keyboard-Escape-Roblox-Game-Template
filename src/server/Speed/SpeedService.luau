local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local DataManager = require(ServerScriptService.Server.Data.Manager)
local SpeedConfig = require(ReplicatedStorage.Shared.Configs.SpeedConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)

local SpeedService = {}

function SpeedService.ApplySpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local equippedTrail = DataManager.Get(player, "EquippedTrail") or ""
	local multiplier = TrailsConfig.GetMultiplierForEquipped(equippedTrail)
	humanoid.WalkSpeed = SpeedConfig.BaseWalkSpeed * multiplier
end

local function onCharacterAdded(player, character)
	if character:WaitForChild("Humanoid", 5) then
		SpeedService.ApplySpeed(player)
	end
end

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

function SpeedService.Start()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return SpeedService
