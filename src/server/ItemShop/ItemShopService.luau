--[[
	ItemShopService

	Server-authoritative rotating item shop. The current stock (which items +
	each one's per-player purchase cap) is a single DataStore record shared by
	every live server, rerolled via an atomic UpdateAsync transform whenever
	it's past due - concurrent servers racing at the restock boundary always
	converge on exactly one committed roll, regardless of what each server
	speculatively computed. MessagingService is a pure notification layer on
	top of that (not the source of truth): every server also independently
	self-schedules a wake-up at the stock's own NextRestockAt, so convergence
	doesn't depend on any message actually being delivered.

	Per-player purchase counts (ItemShopPurchases) are cap-enforcement only
	and are only ever meaningful when read alongside the ItemShopStockId they
	were recorded under - see getPurchasedCount. OwnedItems is a separate,
	permanent, cumulative record of what a player has actually bought, never
	gated by StockId - future equip/multiplier features read from that, not
	from ItemShopPurchases.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ItemsConfig = require(ReplicatedStorage.Shared.Configs.ItemsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local STOCK_STORE = DataStoreService:GetDataStore("ItemShopStock")
local STOCK_KEY = "CurrentStock"
local TOPIC = "ItemShopStockUpdated"
local ATTRIBUTE_SYNC_INTERVAL = 1
local ENSURE_STOCK_RETRY_BACKOFF = 10

type StockItem = { Name: string, MaxPurchasePerPlayer: number }
type Stock = { StockId: number, NextRestockAt: number, Items: { StockItem } }

local ItemShopService = {}

local currentStock: Stock? = nil
local lastSyncedRemaining: number? = nil

local function getItemConfig(itemName: string)
	for _, item in ItemsConfig.Items do
		if item.Name == itemName then
			return item
		end
	end
	return nil
end

local function findStockItem(itemName: string): StockItem?
	if not currentStock then return nil end
	for _, item in currentStock.Items do
		if item.Name == itemName then
			return item
		end
	end
	return nil
end

local function rollNewStock(): Stock
	local pool = table.clone(ItemsConfig.Items)
	local items: { StockItem } = {}

	for _ = 1, math.min(ItemsConfig.ListingInStock, #pool) do
		local index = math.random(1, #pool)
		local picked = table.remove(pool, index)
		table.insert(items, { Name = picked.Name, MaxPurchasePerPlayer = math.random(1, 3) })
	end
	local now = os.time()
	return { StockId = now, NextRestockAt = now + ItemsConfig.RestockEvery, Items = items }
end

-- Only ever moves forward - guards against an out-of-order/duplicate
-- MessagingService delivery regressing a server back to stale data.
local function applyStock(newStock: Stock)
	if not newStock or not newStock.StockId then return end
	if currentStock and newStock.StockId <= currentStock.StockId then return end

	currentStock = newStock
	Net:RemoteEvent("ItemShopRestocked"):FireAllClients()
end

local function broadcastStock(stock: Stock)
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, stock)
	end)
	if not ok then
		warn("ItemShopService: failed to publish stock update:", err)
	end
end

-- Fetches the current stock, atomically rerolling it if it's past due.
-- Returns true and updates currentStock on success, false on DataStore
-- failure (caller backs off and retries rather than crashing the loop).
local function ensureStock(): boolean
	local ok, result = pcall(function()
		return STOCK_STORE:UpdateAsync(STOCK_KEY, function(old: Stock?)
			if old and old.NextRestockAt and old.NextRestockAt > os.time() then
				return old
			end
			return rollNewStock()
		end)
	end)

	if not ok or not result then
		warn("ItemShopService: failed to fetch/roll stock:", result)
		return false
	end

	applyStock(result)
	return true
end

-- Only meaningful alongside the ItemShopStockId it was recorded under - a
-- mismatch means the saved counts belong to a previous (or no) cycle, so
-- they're ignored rather than read, regardless of what's in them.
local function getPurchasedCount(player: Player, itemName: string): number
	if not currentStock then return 0 end
	if DataManager.Get(player, "ItemShopStockId") ~= currentStock.StockId then
		return 0
	end
	local purchases = DataManager.Get(player, "ItemShopPurchases") or {}
	return purchases[itemName] or 0
end

local function incrementPurchasedCount(player: Player, itemName: string)
	if not currentStock then return end

	local purchases = DataManager.Get(player, "ItemShopStockId") == currentStock.StockId
		and DataManager.Get(player, "ItemShopPurchases")
		or {}
	purchases[itemName] = (purchases[itemName] or 0) + 1

	DataManager.Set(player, "ItemShopPurchases", purchases)
	DataManager.Set(player, "ItemShopStockId", currentStock.StockId)
end

-- Permanent, cumulative, never gated by ItemShopStockId - the durable record
-- of what a player owns. A future equip/multiplier feature reads from this,
-- not from ItemShopPurchases.
local function grantOwnedItem(player: Player, itemName: string)
	local owned = DataManager.Get(player, "OwnedItems") or {}
	owned[itemName] = (owned[itemName] or 0) + 1
	DataManager.Set(player, "OwnedItems", owned)
end

local function getStatus(player: Player)
	if not currentStock then
		return { NextRestockAt = os.time(), Items = {} }
	end

	print(`Retrieving item shop status for player {player.Name}`)
	local items = {}
	for _, stockItem in currentStock.Items do
		local itemConfig = getItemConfig(stockItem.Name)
		if itemConfig then
			table.insert(items, {
				Name = itemConfig.Name,
				Multiplier = itemConfig.Multiplier,
				WinsPrice = itemConfig.WinsPrice,
				Rarity = itemConfig.Rarity,
				MaxPurchasePerPlayer = stockItem.MaxPurchasePerPlayer,
				Remaining = math.max(0, stockItem.MaxPurchasePerPlayer - getPurchasedCount(player, itemConfig.Name)),
				RobuxProductId = MonetizationConfig.DevProducts.Items[itemConfig.Rarity] or 0,
			})
		end
	end

	print(items)
	return { NextRestockAt = currentStock.NextRestockAt, Items = items }
end

local function onBuyItemWithWins(player: Player, itemName: string)
	local stockItem = findStockItem(itemName)
	local itemConfig = stockItem and getItemConfig(itemName)
	if not itemConfig then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That item isn't in stock right now.")
		return
	end

	if getPurchasedCount(player, itemName) >= stockItem.MaxPurchasePerPlayer then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You've already bought the max {itemName} for this stock!`)
		return
	end

	local wins = DataManager.Get(player, "Wins") or 0
	if wins < itemConfig.WinsPrice then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You need {itemConfig.WinsPrice} Wins to buy {itemName}!`)
		return
	end

	DataManager.Add(player, "Wins", -itemConfig.WinsPrice)
	incrementPurchasedCount(player, itemName)
	grantOwnedItem(player, itemName)
	Net:RemoteEvent("Notify"):FireClient(player, "success", `Purchased {itemName}!`)
end

local function onRequestItemRobuxPurchase(player: Player, itemName: string)
	local stockItem = findStockItem(itemName)
	local itemConfig = stockItem and getItemConfig(itemName)
	if not itemConfig then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That item isn't in stock right now.")
		return
	end

	if getPurchasedCount(player, itemName) >= stockItem.MaxPurchasePerPlayer then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You've already bought the max {itemName} for this stock!`)
		return
	end

	local productId = MonetizationConfig.DevProducts.Items[itemConfig.Rarity]
	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That item isn't purchasable with Robux yet.")
		return
	end

	DataManager.Set(player, "PendingItemPurchaseName", itemName)
	MonetizationService.PromptPurchaseById(player, productId)
end

local function onRequestRestockRobuxPurchase(player: Player)
	local productId = MonetizationConfig.DevProducts.Restock
	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "Restock isn't purchasable yet.")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

-- One ProductId is now shared by every item of a Rarity, so ProcessReceipt's
-- ProductId alone can't say which item was actually clicked - that intent
-- rides along on the payer's own profile (PendingItemPurchaseName), same
-- reason GiftingService's PendingGiftTargetUserId exists. Falls back to an
-- in-stock (then any) item of the right Rarity if the pending name is
-- missing/mismatched, so a real charge is never left ungranted.
local function resolvePendingItemName(player: Player, rarity: string): string
	local pendingName = DataManager.Get(player, "PendingItemPurchaseName") or ""
	DataManager.Set(player, "PendingItemPurchaseName", "")

	local pendingConfig = pendingName ~= "" and getItemConfig(pendingName)
	if pendingConfig and pendingConfig.Rarity == rarity then
		return pendingName
	end

	warn(`ItemShopService: {rarity} purchase completed with no/mismatched pending item for {player.Name} - falling back`)

	if currentStock then
		for _, stockItem in currentStock.Items do
			local itemConfig = getItemConfig(stockItem.Name)
			if itemConfig and itemConfig.Rarity == rarity then
				return stockItem.Name
			end
		end
	end

	for _, itemConfig in ItemsConfig.Items do
		if itemConfig.Rarity == rarity then
			return itemConfig.Name
		end
	end

	return pendingName
end

-- RegisterConsumable callback for a Rarity's Robux purchase. Fulfillment can
-- happen well after the prompt (even after a server switch), so the cap
-- isn't re-checked here - this codebase has no refund flow, and rejecting a
-- fulfillment after Roblox already charged real money would eat the charge
-- with nothing granted. The abuse ceiling is tiny (cap is 1-3); getStatus
-- clamps Remaining to 0 so the UI never shows negative.
local function fulfillItemPurchase(player: Player, rarity: string)
	local itemName = resolvePendingItemName(player, rarity)
	incrementPurchasedCount(player, itemName)
	grantOwnedItem(player, itemName)
	Net:RemoteEvent("Notify"):FireClient(player, "success", `Purchased {itemName}!`)
end

-- Resets only this player's per-cycle purchase counts (not ownership) so
-- they can buy up to the cap again before the next real restock.
local function fulfillRestockRedemption(player: Player)
	if not currentStock then return end
	DataManager.Set(player, "ItemShopPurchases", {})
	DataManager.Set(player, "ItemShopStockId", currentStock.StockId)
	Net:RemoteEvent("Notify"):FireClient(player, "success", "Item Shop stock refreshed for you!")
end

local function startRestockLoop()
	task.spawn(function()
		while true do
			if not currentStock or not ensureStock() then
				task.wait(ENSURE_STOCK_RETRY_BACKOFF)
			else
				broadcastStock(currentStock)
				task.wait(math.max(1, currentStock.NextRestockAt - os.time()))
			end
		end
	end)
end

local function startAttributeSyncLoop()
	task.spawn(function()
		while true do
			task.wait(ATTRIBUTE_SYNC_INTERVAL)

			if currentStock then
				local remaining = math.max(0, currentStock.NextRestockAt - os.time())
				if lastSyncedRemaining ~= remaining then
					lastSyncedRemaining = remaining
					Workspace:SetAttribute("ItemShopRestockRemainingSeconds", remaining)
				end

				-- Backstop: if the restock loop ever died silently, this
				-- self-heals within a second instead of leaving the server
				-- stuck on an expired stock.
				if remaining <= 0 then
					ensureStock()
				end
			end
		end
	end)
end

function ItemShopService.Start()
	Net:Handle("GetItemShopStatus", getStatus)
	Net:Handle("BuyItemWithWins", onBuyItemWithWins)
	Net:Connect("RequestItemRobuxPurchase", onRequestItemRobuxPurchase)
	Net:Connect("RequestRestockRobuxPurchase", onRequestRestockRobuxPurchase)

	if ensureStock() then
		broadcastStock(currentStock)
	end

	local ok, err = pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(message)
			if message.Data and message.Data.StockId then
				applyStock(message.Data)
			end
		end)
	end)
	if not ok then
		warn("ItemShopService: failed to subscribe to MessagingService:", err)
	end

	startRestockLoop()
	startAttributeSyncLoop()

	for rarity, productId in MonetizationConfig.DevProducts.Items do
		if productId and productId ~= 0 then
			MonetizationService.RegisterConsumable(productId, function(player: Player)
				fulfillItemPurchase(player, rarity)
			end)
		end
	end

	local restockProductId = MonetizationConfig.DevProducts.Restock
	if restockProductId and restockProductId ~= 0 then
		MonetizationService.RegisterConsumable(restockProductId, function(player: Player)
			fulfillRestockRedemption(player)
		end)
	end
end

return ItemShopService
