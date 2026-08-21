--[[
	ItemsInventoryController

	Renders Main.Inventory.ItemsFrame's Owned/Equipped panels. Items are
	equipped per unit (unlike Trails/Auras' single equipped id), so unlike
	ItemShopController this clones one card PER OWNED/EQUIPPED UNIT rather
	than per item type - the card count in each grid IS the quantity, which
	also sidesteps the rarity card template having no quantity sub-label.

	The rarity template frames (<Rarity>ItemFrame) are parked as children of
	their ScrollingFrame's UIGridLayout instance (same trick ItemShop's
	Container.UIListLayout uses) - being one level below the ScrollingFrame
	keeps them out of the grid's own arrangement, and they're authored
	Visible = false in Studio, so no runtime hiding step is needed here.

	Tab visibility (showing/hiding ItemsFrame vs Trails/Auras) is owned by
	InventoryController - this controller only renders contents and reacts to
	the same OpenItemsButton click independently, same pattern ItemShop's
	toggle icon already has two independent listeners (open/close + refresh).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local ItemImageUtil = require(script.Parent.Parent.UI.ItemImageUtil)

local LocalPlayer = Players.LocalPlayer

local ItemsInventoryController = {}

-- Set by Start() to the in-scope refreshStatus closure, so other controllers
-- (e.g. ItemShopController, after a purchase) can force this panel to
-- re-fetch instead of showing stale Owned/Equipped cards until the player
-- next opens the Inventory tab themselves.
local activeRefresh: (() -> ())? = nil

function ItemsInventoryController.Refresh()
	if activeRefresh then
		activeRefresh()
	end
end

local function tryShowLivePrice(button: TextButton, productId: number)
	local label = button:FindFirstChildOfClass("TextLabel")
	if not label then return end

	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			label.Text = tostring(info.PriceInRobux)
		end
	end)
end

local function formatBoostPercent(multiplier: number): string
	return string.format("+%d%% Boost", math.floor(multiplier * 100 + 0.5))
end

function ItemsInventoryController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local mainGui = playerGui:WaitForChild("Main")
	local itemsFrame = mainGui:WaitForChild("Inventory"):WaitForChild("ItemsFrame")

	local ownedPanel = itemsFrame:WaitForChild("OwnedItems")
	local ownedScrolling = ownedPanel:WaitForChild("OwnedItems")
	local ownedHeader = ownedPanel:WaitForChild("Header")
	local ownedAmountLabel = ownedHeader:WaitForChild("OwnedAmount")
	local openItemShopButton = ownedHeader:WaitForChild("OpenItemShop"):WaitForChild("TextButton")

	local equippedPanel = itemsFrame:WaitForChild("EquippedItems")
	local equippedScrolling = equippedPanel:WaitForChild("EquippedItems")
	local equippedHeader = equippedPanel:WaitForChild("Header")
	local equippedAmountLabel = equippedHeader:WaitForChild("EquippedAmount")
	local upgradeSlotButton = equippedHeader:WaitForChild("UpgradeInventorySize"):WaitForChild("TextButton")

	local totalBoostFrame = equippedPanel:WaitForChild("Totalboost+EquipBest")
	local totalBoostLabel = totalBoostFrame:WaitForChild("TotalBoost")
	local equipBestButton = totalBoostFrame:WaitForChild("EquipBest"):WaitForChild("TextButton")
	local unequipAllButton = totalBoostFrame:WaitForChild("UnequipAll"):WaitForChild("TextButton")

	local activeOwnedCards: { Frame } = {}
	local activeEquippedCards: { Frame } = {}
	local refreshStatus -- forward-declared: button handlers below close over this

	local function clearCards(cards: { Frame })
		for _, card in cards do
			card:Destroy()
		end
		table.clear(cards)
	end

	-- unitIndex disambiguates the clone's Name only - every unit of the same
	-- item renders an identical card (name/boost/image). Returns the cloned
	-- card Frame plus its inner "Item" TextButton (the actual click target).
	local function buildCard(scrollingFrame: Instance, item, unitIndex: number): (Frame?, TextButton?)
		local templates = scrollingFrame:FindFirstChildOfClass("UIGridLayout")
		local template = templates and (templates:FindFirstChild(`{item.Rarity}ItemFrame`) or templates:FindFirstChild("CommonItemFrame"))
		if not template then return nil, nil end

		local card = template:Clone()
		card.Name = `{item.Name}_{unitIndex}`
		card.Visible = true
		-- Negated so higher-multiplier items sort first (ascending LayoutOrder = top of grid).
		card.LayoutOrder = -math.floor(item.Multiplier * 100000)

		local itemButton = card:FindFirstChild("Item")
		if itemButton then
			local itemNameLabel = itemButton:FindFirstChild("ItemName")
			if itemNameLabel then itemNameLabel.Text = item.Name end

			local boostLabel = itemButton:FindFirstChildOfClass("TextLabel")
			if boostLabel then boostLabel.Text = formatBoostPercent(item.Multiplier) end

			local placeholderImage = itemButton:FindFirstChild("ImageLabel")
			if placeholderImage then
				ItemImageUtil.ApplyItemImage(placeholderImage, item.Name)
			end
		end

		card.Parent = scrollingFrame
		return card, itemButton
	end

	refreshStatus = function()
		local status = Net:Invoke("GetItemsInventoryStatus")
		if not status then return end

		clearCards(activeOwnedCards)
		clearCards(activeEquippedCards)

		local totalOwnedUnits = 0
		local totalBoost = 0

		for _, item in status.Items do
			totalOwnedUnits += item.Owned - item.Equipped
			totalBoost += item.Equipped * item.Multiplier

			for i = 1, item.Owned - item.Equipped do
				local card, itemButton = buildCard(ownedScrolling, item, i)
				if card then table.insert(activeOwnedCards, card) end
				if itemButton then
					itemButton.Activated:Connect(function()
						Net:Invoke("EquipOwnedItem", item.Name)
						refreshStatus()
					end)
				end
			end

			for i = 1, item.Equipped do
				local card, itemButton = buildCard(equippedScrolling, item, i)
				if card then table.insert(activeEquippedCards, card) end
				if itemButton then
					itemButton.Activated:Connect(function()
						Net:Invoke("UnequipOwnedItem", item.Name)
						refreshStatus()
					end)
				end
			end
		end

		ownedAmountLabel.Text = `Owned ({totalOwnedUnits})`
		equippedAmountLabel.Text = `Equipped ({status.UsedSlots}/{status.SlotCap})`
		totalBoostLabel.Text = formatBoostPercent(totalBoost)
	end

	activeRefresh = refreshStatus

	equipBestButton.Activated:Connect(function()
		Net:Invoke("EquipBestItems")
		refreshStatus()
	end)

	unequipAllButton.Activated:Connect(function()
		Net:Invoke("UnequipAllItems")
		refreshStatus()
	end)

	openItemShopButton.Activated:Connect(function()
		PopupController.Open(mainGui:WaitForChild("ItemShop"))
	end)

	upgradeSlotButton.Activated:Connect(function()
		Net:RemoteEvent("RequestUpgradeItemSlotPurchase"):FireServer()
	end)

	-- Independent of InventoryController's tab-switch visibility wiring -
	-- same "second listener on the same button" pattern ItemShop/Inventory
	-- already use to separate open/close from data refresh.
	local openItemsButton = mainGui.Inventory:WaitForChild("OpenItemsButton"):FindFirstChildOfClass("TextButton")
	if openItemsButton then
		openItemsButton.Activated:Connect(refreshStatus)
	end

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then return end
		if productId == MonetizationConfig.DevProducts.UpgradeItemSlot then
			refreshStatus()
		end
	end)

	refreshStatus()
end

return ItemsInventoryController
