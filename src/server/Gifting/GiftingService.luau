--[[
	GiftingService

	Lets a player pay Robux to grant an Item Shop item or a Treadmill to a
	DIFFERENT player (any Roblox username, online or not). Fully isolated
	from ItemShopService/ShopService/MonetizationService's existing purchase
	paths - gifting uses its own ProductIds (MonetizationConfig.DevProducts.
	GiftItems/GiftTreadmills) so none of that already-shipped, real-money
	code has to change.

	Recipient identity has to survive from "click Send Gift" (prompt time)
	to ProcessReceipt firing, which can happen much later, even on a
	different server - so it rides along on the PAYER's own profile
	(PendingGiftTargetUserId), the same way ItemShopStockId/ItemShopPurchases
	already ride along for a similar reason.

	If the recipient isn't in this server when fulfillment runs, the gift is
	queued in GiftMailbox AND a cross-server ping (MessagingService, same
	broadcast/subscribe pattern ItemShopService uses for stock updates) is
	sent so whichever server the recipient is actually in right now can
	drain the mailbox immediately instead of making them leave and rejoin.
	The ping only ever triggers the same atomic mailbox drain PlayerAdded
	already uses, so a dropped/duplicate/late ping can't cause a double
	grant or a lost one - PlayerAdded's drain remains the durable fallback.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local MessagingService = game:GetService("MessagingService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ItemsConfig = require(ReplicatedStorage.Shared.Configs.ItemsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local GiftMailbox = require(script.Parent.GiftMailbox)

local PROFILE_WAIT_TIMEOUT = 15 -- seconds to wait for this player's own profile to finish loading before giving up on draining their mailbox this join
local GIFT_PING_TOPIC = "GiftMailboxPing"

local GiftingService = {}

local function onResolveGiftRecipient(_player: Player, username: string)
	if type(username) ~= "string" or username == "" then
		return nil
	end

	local ok, userId = pcall(function()
		return Players:GetUserIdFromNameAsync(username)
	end)
	if not ok or not userId then
		return nil
	end

	return { UserId = userId, Username = username }
end

local function resolveGiftTarget(payer: Player): number
	local targetUserId = DataManager.Get(payer, "PendingGiftTargetUserId") or 0
	DataManager.Set(payer, "PendingGiftTargetUserId", 0)

	if targetUserId == 0 then
		warn(`GiftingService: gift purchase completed with no pending target - crediting payer {payer.Name} instead`)
		return payer.UserId
	end

	return targetUserId
end

-- One ProductId is now shared by every item of a Rarity (see
-- MonetizationConfig.DevProducts.GiftItems), so ProcessReceipt's ProductId
-- alone can't say which item was actually gifted - that rides along on the
-- payer's own profile (PendingGiftItemName), kept separate from
-- ItemShopService's PendingItemPurchaseName so a delayed receipt from one
-- flow can't clobber the other's in-flight pending item. Falls back to any
-- item of the right Rarity if the pending name is missing/mismatched, so a
-- real charge is never left ungranted (gifting isn't stock-gated, unlike the
-- regular buy path, so there's no "prefer in-stock" tier here).
local function resolveGiftItemName(payer: Player, rarity: string): string
	local pendingName = DataManager.Get(payer, "PendingGiftItemName") or ""
	DataManager.Set(payer, "PendingGiftItemName", "")

	local pendingConfig = pendingName ~= "" and ItemsConfig.GetItem(pendingName)
	if pendingConfig and pendingConfig.Rarity == rarity then
		return pendingName
	end

	warn(`GiftingService: {rarity} gift completed with no/mismatched pending item for payer {payer.Name} - falling back`)

	for _, itemConfig in ItemsConfig.Items do
		if itemConfig.Rarity == rarity then
			return itemConfig.Name
		end
	end

	return pendingName
end

-- Best-effort nudge so whichever OTHER server the recipient is actually in
-- right now can drain their mailbox immediately - never the only delivery
-- path (GiftMailbox.Enqueue already happened, and PlayerAdded drains it
-- durably on next join regardless of whether this publish succeeds).
local function broadcastGiftPing(targetUserId: number)
	local ok, err = pcall(function()
		MessagingService:PublishAsync(GIFT_PING_TOPIC, { UserId = targetUserId })
	end)
	if not ok then
		warn("GiftingService: failed to publish gift ping:", err)
	end
end

local function deliverItem(targetUserId: number, itemName: string)
	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	if targetPlayer and DataManager.Profiles[targetPlayer] then
		print("Player found in server, delivering him the gift directly")
		local owned = DataManager.Get(targetPlayer, "OwnedItems") or {}
		owned[itemName] = (owned[itemName] or 0) + 1
		DataManager.Set(targetPlayer, "OwnedItems", owned)
		Net:RemoteEvent("Notify"):FireClient(targetPlayer, "success", `You received a gift {itemName}!`)
	else
		GiftMailbox.Enqueue(targetUserId, "Item", itemName)
		broadcastGiftPing(targetUserId)
	end
end

local function deliverTreadmill(targetUserId: number, passId: string)
	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	if targetPlayer and DataManager.Profiles[targetPlayer] then
		MonetizationService.GrantPass(targetPlayer, "Treadmills", passId)
		Net:RemoteEvent("Notify"):FireClient(targetPlayer, "success", `You received a gifted {passId} Treadmill!`)
	else
		GiftMailbox.Enqueue(targetUserId, "Treadmill", passId)
		broadcastGiftPing(targetUserId)
	end
end

local function onRequestSendGift(player: Player, kind: string, name: string, targetUserId: number)
	if type(targetUserId) ~= "number" or targetUserId <= 0 or targetUserId % 1 ~= 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "Pick a valid player to gift first.")
		return
	end

	if targetUserId == player.UserId then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "You can't gift yourself!")
		return
	end

	local productId: number?

	if kind == "Item" then
		local itemConfig = ItemsConfig.GetItem(name)
		if not itemConfig then
			Net:RemoteEvent("Notify"):FireClient(player, "error", "That item doesn't exist.")
			return
		end
		productId = MonetizationConfig.DevProducts.GiftItems[itemConfig.Rarity]
	elseif kind == "Treadmill" then
		if not MonetizationConfig.GamePasses.Treadmills[name] then
			Net:RemoteEvent("Notify"):FireClient(player, "error", "That treadmill doesn't exist.")
			return
		end
		productId = MonetizationConfig.DevProducts.GiftTreadmills[name]
	else
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That can't be gifted.")
		return
	end

	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "Gifting isn't available for that yet.")
		return
	end

	DataManager.Set(player, "PendingGiftTargetUserId", targetUserId)
	if kind == "Item" then
		DataManager.Set(player, "PendingGiftItemName", name)
	end
	MonetizationService.PromptPurchaseById(player, productId)
end

-- Shared by both PlayerAdded and the cross-server gift ping below - either
-- way, DataManager.Profiles[player] may not be set yet (GiftingService's own
-- PlayerAdded runs independently of Data/init.lua's, both task.spawn'd by
-- init.server.luau), and draining the mailbox before the profile loads would
-- clear it from the DataStore but fail to actually grant anything (DataManager
-- writes silently no-op with no loaded profile) - losing the gift for good.
local function waitForProfileThenDrain(player: Player)
	local waited = 0
	while not DataManager.Profiles[player] and player.Parent == Players and waited < PROFILE_WAIT_TIMEOUT do
		task.wait(0.25)
		waited += 0.25
	end
	if not DataManager.Profiles[player] then return end

	for _, entry in GiftMailbox.DrainForPlayer(player.UserId) do
		if entry.Kind == "Item" then
			deliverItem(player.UserId, entry.Name)
		elseif entry.Kind == "Treadmill" then
			deliverTreadmill(player.UserId, entry.Name)
		end
	end
end

local function onPlayerAdded(player: Player)
	task.spawn(waitForProfileThenDrain, player)
end

function GiftingService.Start()
	Net:Handle("ResolveGiftRecipient", onResolveGiftRecipient)
	Net:Connect("RequestSendGift", onRequestSendGift)

	for rarity, productId in MonetizationConfig.DevProducts.GiftItems do
		if productId and productId ~= 0 then
			MonetizationService.RegisterConsumable(productId, function(payer: Player)
				local targetUserId = resolveGiftTarget(payer)
				local itemName = resolveGiftItemName(payer, rarity)
				deliverItem(targetUserId, itemName)
			end)
		end
	end

	for passId, productId in MonetizationConfig.DevProducts.GiftTreadmills do
		if productId and productId ~= 0 then
			MonetizationService.RegisterConsumable(productId, function(payer: Player)
				deliverTreadmill(resolveGiftTarget(payer), passId)
			end)
		end
	end

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	local ok, err = pcall(function()
		MessagingService:SubscribeAsync(GIFT_PING_TOPIC, function(message)
			local userId = message.Data and message.Data.UserId
			if type(userId) ~= "number" then return end

			local player = Players:GetPlayerByUserId(userId)
			if player then
				task.spawn(waitForProfileThenDrain, player)
			end
		end)
	end)
	if not ok then
		warn("GiftingService: failed to subscribe to gift ping topic:", err)
	end
end

return GiftingService
