local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local RingsConfig = require(ReplicatedStorage.Shared.Configs.RingsConfig)
local LevelConfig = require(ReplicatedStorage.Shared.Configs.LevelConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local LevelService = require(ServerScriptService.Server.Level.LevelService)
local TeleportService = require(ServerScriptService.Server.Teleport.TeleportService)

local RingService = {}

local touchDebounce = {}

-- Rings never move, so each ring's stage only needs to be resolved once and
-- reused for the life of the server.
local ringStage: { [BasePart]: number } = {}

local lastClaimTime: { [Player]: { [BasePart]: number } } = {}

local function getRingStage(ring: BasePart): number
	local cached = ringStage[ring]
	if cached then return cached end

	-- Rings this close to world start can have no WinHitbox behind them yet -
	-- treat that as the easiest stage rather than leaving the ring unusable.
	local stage = TeleportService.GetReviveStageFromPosition(ring.Position) or 1
	ringStage[ring] = stage
	return stage
end

local function getXpForClaim(player: Player, ring: BasePart): number
	local stage = math.clamp(getRingStage(ring), 1, RingsConfig.TotalStages)
	local level = DataManager.Get(player, "Level") or 1
	local xpDelta = LevelConfig.GetXpRequiredForLevel(level + 1) - LevelConfig.GetXpRequiredForLevel(level)

	local percent = RingsConfig.MinBonusPercent
		+ (stage - 1) / (RingsConfig.TotalStages - 1) * (RingsConfig.MaxBonusPercent - RingsConfig.MinBonusPercent)

	return math.floor(xpDelta * percent)
end

local function getState(player: Player, ring: BasePart)
	local lastClaim = lastClaimTime[player] and lastClaimTime[player][ring]
	local elapsed = lastClaim and (os.clock() - lastClaim) or math.huge
	local ready = elapsed >= RingsConfig.CooldownSeconds

	return {
		Xp = getXpForClaim(player, ring),
		Ready = ready,
		SecondsLeft = ready and 0 or math.ceil(RingsConfig.CooldownSeconds - elapsed),
	}
end

local function onRingTouched(ring: BasePart, hit: BasePart)
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then return end

	if touchDebounce[player] then return end
	touchDebounce[player] = true
	task.delay(1, function()
		touchDebounce[player] = nil
	end)

	local state = getState(player, ring)
	if not state.Ready then return end

	lastClaimTime[player] = lastClaimTime[player] or {}
	lastClaimTime[player][ring] = os.clock()

	LevelService.GrantXp(player, state.Xp)
	Net:RemoteEvent("RingClaimed"):FireClient(player, ring, state.Xp)
end

function RingService.Start()
	for _, ring in CollectionService:GetTagged(Tags.RingHitbox) do
		ring.Touched:Connect(function(hit)
			onRingTouched(ring, hit)
		end)
	end

	Net:Handle("GetRingState", function(player: Player, ring: BasePart)
		if not ring or not ring:IsA("BasePart") or not CollectionService:HasTag(ring, Tags.RingHitbox) then
			return nil
		end
		return getState(player, ring)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastClaimTime[player] = nil
		touchDebounce[player] = nil
	end)
end

return RingService
