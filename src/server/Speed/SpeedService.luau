local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local DataManager = require(ServerScriptService.Server.Data.Manager)
local SpeedConfig = require(ReplicatedStorage.Shared.Configs.SpeedConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local SpeedService = {}

-- Session-only: a manually-set custom speed survives respawns but not level-ups
-- or rejoins, so it's kept in memory here rather than in the saved profile.
local customSpeeds = {}

function SpeedService.ApplySpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	DataManager.YieldUntilProfileLoaded(player)

	local level = DataManager.Get(player, "Level") or 1
	local maxSpeed = SpeedConfig.GetSpeedForLevel(level)
	local customSpeed = customSpeeds[player]
	if customSpeed then
		humanoid.WalkSpeed = math.clamp(customSpeed, SpeedConfig.MinCustomSpeed, maxSpeed)
	else
		humanoid.WalkSpeed = maxSpeed
	end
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

function SpeedService.ResetCustomSpeed(player: Player)
	customSpeeds[player] = nil
	SpeedService.ApplySpeed(player)
end

local function OnSetCustomSpeed(player: Player, desiredSpeed)
	if typeof(desiredSpeed) ~= "number" or desiredSpeed ~= desiredSpeed then
		warn(`SpeedService: {player.Name} sent a non-numeric/NaN speed`)
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That's not a valid speed.")
		return
	end

	local level = DataManager.Get(player, "Level") or 1
	local maxSpeed = SpeedConfig.GetSpeedForLevel(level)

	if desiredSpeed < SpeedConfig.MinCustomSpeed or desiredSpeed > maxSpeed then
		warn(`SpeedService: {player.Name} requested {desiredSpeed}, outside allowed range {SpeedConfig.MinCustomSpeed}-{maxSpeed}`)
		Net:RemoteEvent("Notify"):FireClient(player, "error", `Speed must be between {SpeedConfig.MinCustomSpeed} and {maxSpeed}.`)
		return
	end

	customSpeeds[player] = desiredSpeed

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	humanoid.WalkSpeed = desiredSpeed
end

function SpeedService.Start()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player)
		customSpeeds[player] = nil
	end)

	Net:Connect("SetCustomSpeed", OnSetCustomSpeed)
end

return SpeedService
