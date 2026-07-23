--[[
	PlusPercentXpService

	Sells a one-time flat "Xp" bonus equal to a configured percentage
	(PlusPercentXpConfig) of whatever the player's Xp stat happens to be
	at the moment of purchase - repeatable, not permanent ownership, so this
	registers 3 consumables (MonetizationConfig.DevProducts.PlusPercentXp)
	rather than using the GamePasses/OwnsPass pattern.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PlusPercentXpConfig = require(ReplicatedStorage.Shared.Configs.PlusPercentXpConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local LevelService = require(ServerScriptService.Server.Level.LevelService)

local PlusPercentXpService = {}

local function onOptionPurchased(player: Player, optionName: string)
	local percent = PlusPercentXpConfig[optionName]
	if not percent then
		warn(`PlusPercentXpService: no PlusPercentXpConfig entry for "{optionName}"`)
		return
	end

	local currentXp = DataManager.Get(player, "Xp") or 0
	local bonus = math.floor(currentXp * percent)
	LevelService.GrantXp(player, bonus)
	Net:RemoteEvent("Notify"):FireClient(player, "success", `+{NumberFormat.Format(bonus)} XP!`)
end

local function onRequestPlusPercentXp(player: Player, optionName: string)
	local productId = MonetizationConfig.DevProducts.PlusPercentXp and MonetizationConfig.DevProducts.PlusPercentXp[optionName]
	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That isn't purchasable yet.")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function PlusPercentXpService.Start()
	local products = MonetizationConfig.DevProducts.PlusPercentXp
	if products then
		for optionName, productId in products do
			if productId ~= 0 then
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					onOptionPurchased(player, optionName)
				end)
			end
		end
	end

	Net:Connect("RequestPlusPercentXp", onRequestPlusPercentXp)
end

return PlusPercentXpService
