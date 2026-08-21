--[[
	ItemShopController

	Renders the rotating item shop into PlayerGui.Main.ItemShop. Open/close
	show-hide animation is already fully handled by the generic
	PopupController (via the frame's existing ToggleButton/CloseButton
	ObjectValues) - this controller only renders contents and refreshes them.

	Stock composition changes every restock (unlike Inventory's static
	per-item cards), so every refresh destroys and rebuilds the item cards
	from scratch rather than updating in place. Rarity template frames live
	under Container.UIListLayout (parked there specifically so the list
	layout ignores them) and are only ever Clone()'d from, never mutated.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local GiftingController = require(script.Parent.Parent.Gifting.GiftingController)
local ItemsInventoryController = require(script.Parent.Parent.ItemsInventory.ItemsInventoryController)
local ItemImageUtil = require(script.Parent.Parent.UI.ItemImageUtil)

-- Container's UIListLayout is Horizontal with SortOrder = LayoutOrder, so
-- this ranking controls left-to-right placement - lower rarity first (left),
-- higher rarity last (right).
local RARITY_ORDER = {
	Common = 1,
	UnCommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
	Secret = 7,
}

local LocalPlayer = Players.LocalPlayer

local ItemShopController = {}

-- Robux prices don't change during a session - cached by ProductId so
-- repeated refreshes (every restock, every buy) don't re-hit
-- MarketplaceService:GetProductInfo for the same items over and over.
local priceCache: { [number]: number } = {}

local function tryShowLivePrice(button: TextButton, productId: number)
	local label = button:FindFirstChildOfClass("TextLabel")
	if not label then return end

	local cachedPrice = priceCache[productId]
	if cachedPrice then
		label.Text = tostring(cachedPrice)
		return
	end

	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			priceCache[productId] = info.PriceInRobux
			label.Text = tostring(info.PriceInRobux)
		end
	end)
end

local function formatMultiplier(multiplier: number): string
	-- Round before formatting - multiplier * 100 isn't always an exact
	-- integer due to float imprecision (e.g. .03 * 100), and string.format's
	-- %d errors on a non-integer float.
	return string.format("+%d%% Boost", math.floor(multiplier * 100 + 0.5))
end

local function formatRestockCountdown(remainingSeconds: number): string
	local minutes = math.floor(remainingSeconds / 60)
	local seconds = remainingSeconds % 60
	return `New items in {minutes}m: {seconds}s`
end

function ItemShopController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local itemShopFrame = playerGui:WaitForChild("Main"):WaitForChild("ItemShop")
	local background = itemShopFrame:WaitForChild("BackGround")
	local container = background:WaitForChild("Container")
	local uiListLayout = container:WaitForChild("UIListLayout")
	local timerBackgroundFrame = background:WaitForChild("TimerBackgroundFrame")
	local timerText = timerBackgroundFrame:WaitForChild("TimerText")
	local restockButton = timerBackgroundFrame:WaitForChild("Restock"):WaitForChild("TextButton")

	local knownProductIds: { [number]: boolean } = {}
	local activeCards: { [string]: Frame } = {}
	local refreshStatus -- forward-declared: button handlers below close over this
	local refreshToken = 0 -- guards against overlapping refreshStatus() calls (see below)

	local function clearCards()
		for _, card in activeCards do
			card:Destroy()
		end
		table.clear(activeCards)
	end

	local function buildCard(item)
		local template = uiListLayout:FindFirstChild(item.Rarity) or uiListLayout:FindFirstChild("Common")
		if not template then return end

		local card = template:Clone()
		card.Name = item.Name
		card.Visible = true
		card.LayoutOrder = RARITY_ORDER[item.Rarity] or 0

		local info = card:FindFirstChild("Info")
		if info then
			local itemNameLabel = info:FindFirstChild("ItemName")
			if itemNameLabel then itemNameLabel.Text = item.Name end

			local multiplierLabel = info:FindFirstChild("Multiplier")
			if multiplierLabel then multiplierLabel.Text = formatMultiplier(item.Multiplier) end
		end

		local stockAmount = card:FindFirstChild("StockAmount")
		local stockAmountLabel = stockAmount and stockAmount:FindFirstChild("TextLabel")
		if stockAmountLabel then
			stockAmountLabel.Text = `{item.Remaining}/{item.MaxPurchasePerPlayer}`
		end

		local buyWithWinsFrame = card:FindFirstChild("BuyWithWins")
		local buyWithWinsButton = buyWithWinsFrame and buyWithWinsFrame:FindFirstChildOfClass("TextButton")
		if buyWithWinsButton then
			local priceLabel = buyWithWinsButton:FindFirstChildOfClass("TextLabel")
			if priceLabel then priceLabel.Text = NumberFormat.Format(item.WinsPrice) end

			buyWithWinsButton.Activated:Connect(function()
				Net:Invoke("BuyItemWithWins", item.Name)
				refreshStatus()
				ItemsInventoryController.Refresh()
			end)
		end

		local buyWithRobuxFrame = card:FindFirstChild("BuyWithRobux")
		local buyWithRobuxButton = buyWithRobuxFrame and buyWithRobuxFrame:FindFirstChildOfClass("TextButton")
		if buyWithRobuxButton then
			buyWithRobuxButton.Activated:Connect(function()
				Net:RemoteEvent("RequestItemRobuxPurchase"):FireServer(item.Name)
			end)

			if item.RobuxProductId and item.RobuxProductId ~= 0 then
				tryShowLivePrice(buyWithRobuxButton, item.RobuxProductId)
				knownProductIds[item.RobuxProductId] = true
			end
		end

		local placeholderImage = card:FindFirstChild("ImageLabel")
		if placeholderImage then
			ItemImageUtil.ApplyItemImage(placeholderImage, item.Name)
		end

		local giftFrame = card:FindFirstChild("Gift")
		local giftButton = giftFrame and giftFrame:FindFirstChildOfClass("TextButton")
		if giftButton then
			giftButton.Activated:Connect(function()
				GiftingController.OpenFor("Item", item.Name)
			end)
		end

		card.Parent = container
		activeCards[item.Name] = card
	end

	-- refreshStatus is called from 5 different triggers (initial load, the
	-- toggle icon, both buy buttons, the restock broadcast, and purchase-
	-- finished) - Net:Invoke is an async round-trip, so two calls can
	-- overlap under real network latency. Without this token, whichever
	-- call's Invoke resolves LAST wins the clearCards()+rebuild, silently
	-- overwriting activeCards[item.Name] and leaking the other call's card
	-- as an orphan that's never destroyed - a stale, duplicate-looking card
	-- for whatever item was in stock during the abandoned call.
	refreshStatus = function()
		refreshToken += 1
		local thisToken = refreshToken

		local status = Net:Invoke("GetItemShopStatus")
		if not status then return end
		if thisToken ~= refreshToken then return end -- a newer refresh superseded this one

		clearCards()
		for _, item in status.Items do
			buildCard(item)
		end
	end

	local function updateTimerText()
		local remaining = Workspace:GetAttribute("ItemShopRestockRemainingSeconds") or 0
		timerText.Text = formatRestockCountdown(remaining)
	end

	updateTimerText()
	Workspace:GetAttributeChangedSignal("ItemShopRestockRemainingSeconds"):Connect(updateTimerText)

	restockButton.Activated:Connect(function()
		Net:RemoteEvent("RequestRestockRobuxPurchase"):FireServer()
	end)

	Net:Connect("ItemShopRestocked", refreshStatus)

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then return end
		if knownProductIds[productId] or productId == MonetizationConfig.DevProducts.Restock then
			refreshStatus()
		end
		if knownProductIds[productId] then
			ItemsInventoryController.Refresh()
		end
	end)

	refreshStatus()
end

return ItemShopController
