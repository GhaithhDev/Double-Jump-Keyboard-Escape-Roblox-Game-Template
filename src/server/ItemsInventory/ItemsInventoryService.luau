--[[
	ItemsInventoryService

	Equip/unequip for items already owned via the Item Shop (OwnedItems).
	Unlike Trails/Auras (single equipped id each), Items are equipped per
	unit: EquippedItems is a {[itemName]=count} table, capped by
	ItemEquipSlots (a purchasable slot count), and each equipped unit
	contributes its own Multiplier additively - see ItemsConfig.
	GetMultiplierForEquipped. XpPerPress reads EquippedItems directly on the
	server; this service's only replication job is keeping the client's
	display/prediction-only PlayerData.ItemsMultiplier number in sync
	(never persisted - same pattern as SpeedPassService/TreadmillService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ItemsConfig = require(ReplicatedStorage.Shared.Configs.ItemsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local ItemsInventoryService = {}

local function sumValues(counts: { [string]: number }): number
	local total = 0
	for _, count in counts do
		total += count
	end
	return total
end

local function syncMultiplier(player: Player)
	local equipped = DataManager.Get(player, "EquippedItems") or {}
	DataManager.SyncToClient(player, "ItemsMultiplier", ItemsConfig.GetMultiplierForEquipped(equipped))
end

local function getStatus(player: Player)
	local owned = DataManager.Get(player, "OwnedItems") or {}
	local equipped = DataManager.Get(player, "EquippedItems") or {}
	local slotCap = DataManager.Get(player, "ItemEquipSlots") or 0

	local items = {}
	for _, itemConfig in ItemsConfig.Items do
		local ownedCount = owned[itemConfig.Name] or 0
		if ownedCount > 0 then
			table.insert(items, {
				Name = itemConfig.Name,
				Rarity = itemConfig.Rarity,
				Multiplier = itemConfig.Multiplier,
				Owned = ownedCount,
				Equipped = equipped[itemConfig.Name] or 0,
			})
		end
	end

	return { Items = items, SlotCap = slotCap, UsedSlots = sumValues(equipped) }
end

local function onEquipOwnedItem(player: Player, itemName: string)
	local itemConfig = ItemsConfig.GetItem(itemName)
	if not itemConfig then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That item doesn't exist.")
		return
	end

	local owned = DataManager.Get(player, "OwnedItems") or {}
	local equipped = DataManager.Get(player, "EquippedItems") or {}
	local ownedCount = owned[itemName] or 0
	local equippedCount = equipped[itemName] or 0

	if equippedCount >= ownedCount then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You don't have another {itemName} to equip!`)
		return
	end

	local slotCap = DataManager.Get(player, "ItemEquipSlots") or 0
	if sumValues(equipped) >= slotCap then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "You don't have any free item slots!")
		return
	end

	equipped[itemName] = equippedCount + 1
	DataManager.Set(player, "EquippedItems", equipped)
	syncMultiplier(player)
	Net:RemoteEvent("Notify"):FireClient(player, "success", `Equipped {itemName}!`)
end

local function onUnequipOwnedItem(player: Player, itemName: string)
	local equipped = DataManager.Get(player, "EquippedItems") or {}
	local equippedCount = equipped[itemName] or 0

	if equippedCount <= 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You don't have {itemName} equipped!`)
		return
	end

	equipped[itemName] = equippedCount - 1
	DataManager.Set(player, "EquippedItems", equipped)
	syncMultiplier(player)
	Net:RemoteEvent("Notify"):FireClient(player, "success", `Unequipped {itemName}!`)
end

-- Greedily fills every slot with the highest-Multiplier owned units first.
-- Optimal here since the total is a flat additive sum and every unit costs
-- exactly 1 slot regardless of which item it is.
local function onEquipBestItems(player: Player)
	local owned = DataManager.Get(player, "OwnedItems") or {}
	local slotCap = DataManager.Get(player, "ItemEquipSlots") or 0

	local units = {}
	for itemName, count in owned do
		local itemConfig = ItemsConfig.GetItem(itemName)
		if itemConfig then
			for _ = 1, count do
				table.insert(units, itemConfig)
			end
		end
	end
	table.sort(units, function(a, b)
		return a.Multiplier > b.Multiplier
	end)

	local equipped = {}
	for i = 1, math.min(slotCap, #units) do
		local name = units[i].Name
		equipped[name] = (equipped[name] or 0) + 1
	end

	DataManager.Set(player, "EquippedItems", equipped)
	syncMultiplier(player)
	Net:RemoteEvent("Notify"):FireClient(player, "success", "Equipped your best items!")
end

local function onUnequipAllItems(player: Player)
	DataManager.Set(player, "EquippedItems", {})
	syncMultiplier(player)
	Net:RemoteEvent("Notify"):FireClient(player, "success", "Unequipped all items!")
end

local function onRequestUpgradeItemSlotPurchase(player: Player)
	local productId = MonetizationConfig.DevProducts.UpgradeItemSlot
	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "Item slot upgrades aren't purchasable yet.")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

local function fulfillUpgradeItemSlot(player: Player)
	DataManager.Add(player, "ItemEquipSlots", 1)
	Net:RemoteEvent("Notify"):FireClient(player, "success", "Gained an item slot!")
end

local function onPlayerAdded(player: Player)
	syncMultiplier(player)
end

function ItemsInventoryService.Start()
	Net:Handle("GetItemsInventoryStatus", getStatus)
	Net:Handle("EquipOwnedItem", onEquipOwnedItem)
	Net:Handle("UnequipOwnedItem", onUnequipOwnedItem)
	Net:Handle("EquipBestItems", onEquipBestItems)
	Net:Handle("UnequipAllItems", onUnequipAllItems)
	Net:Connect("RequestUpgradeItemSlotPurchase", onRequestUpgradeItemSlotPurchase)

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	local upgradeProductId = MonetizationConfig.DevProducts.UpgradeItemSlot
	if upgradeProductId and upgradeProductId ~= 0 then
		MonetizationService.RegisterConsumable(upgradeProductId, fulfillUpgradeItemSlot)
	end
end

return ItemsInventoryService
