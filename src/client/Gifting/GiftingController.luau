--[[
	GiftingController

	Owns Main.GiftFrame (shared by both giftable categories - Item Shop items
	and Treadmills). Other controllers call GiftingController.OpenFor(kind,
	name, treadmillImage) from their own Gift buttons
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local ItemImageUtil = require(script.Parent.Parent.UI.ItemImageUtil)

local LocalPlayer = Players.LocalPlayer

local GiftingController = {}

-- Populated by Start() - OpenFor is called by other controllers, potentially
-- before this module's own Start() has run in the auto-discovery bootstrap,
-- but in practice never happens before then since it's only ever reached via
-- a player clicking a Gift button, long after every controller has started.
local giftFrame: Frame
local itemNameLabel: TextLabel
local itemPicture: ImageLabel
local playerAvatar: ImageLabel
local playernameLabel: TextLabel
local usernameBox: TextBox
local sendGiftButton: TextButton

local activeKind: string? = nil
local activeName: string? = nil
local resolvedTargetUserId: number? = nil
local searchToken = 0

local function isKnownGiftProductId(productId: number): boolean
	for _, id in MonetizationConfig.DevProducts.GiftItems do
		if id == productId then return true end
	end
	for _, id in MonetizationConfig.DevProducts.GiftTreadmills do
		if id == productId then return true end
	end
	return false
end

local function setSendGiftEnabled(enabled: boolean)
	sendGiftButton.Interactable = enabled
	sendGiftButton.AutoButtonColor = enabled
end

local function resetSearch()
	resolvedTargetUserId = nil
	playernameLabel.Text = ""
	playerAvatar.Image = ""
	setSendGiftEnabled(false)
end

local function setPicture(kind: string, name: string, treadmillImage: ImageLabel?)
	if kind == "Item" then
		ItemImageUtil.ApplyItemImage(itemPicture, name)
	else
		ItemImageUtil.Apply(itemPicture, treadmillImage and treadmillImage.Image)
	end
end

function GiftingController.OpenFor(kind: string, name: string, treadmillImage: ImageLabel?)
	activeKind = kind
	activeName = name
	itemNameLabel.Text = name
	setPicture(kind, name, treadmillImage)
	usernameBox.Text = ""
	resetSearch()
	PopupController.Open(giftFrame)
end

function GiftingController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	giftFrame = playerGui:WaitForChild("Main"):WaitForChild("GiftFrame")

	local outerBackground = giftFrame:WaitForChild("BackGround")
	local innerBackground = outerBackground:WaitForChild("Background")

	itemNameLabel = giftFrame:WaitForChild("ItemName"):WaitForChild("TextLabel")
	itemPicture = innerBackground:WaitForChild("ItemPictureFrame"):WaitForChild("ImageLabel")
	playerAvatar = innerBackground:WaitForChild("PlayerAvatar"):WaitForChild("ImageLabel")
	playernameLabel = giftFrame:WaitForChild("Playername"):WaitForChild("TextLabel")
	usernameBox = outerBackground:WaitForChild("EnterUsername"):WaitForChild("TextBox")
	sendGiftButton = outerBackground:WaitForChild("SendGift"):WaitForChild("TextButton")

	setSendGiftEnabled(false)

	usernameBox.FocusLost:Connect(function(enterPressed)
		if not enterPressed then return end

		local username = usernameBox.Text
		if username == "" then return end

		searchToken += 1
		local thisToken = searchToken
		resetSearch()
		playernameLabel.Text = "Searching..."

		task.spawn(function()
			local result = Net:Invoke("ResolveGiftRecipient", username)
			if thisToken ~= searchToken then return end -- a newer search superseded this one

			if not result then
				playernameLabel.Text = "Player not found"
				return
			end

			playernameLabel.Text = result.Username
			resolvedTargetUserId = result.UserId
			setSendGiftEnabled(true)

			task.spawn(function()
				local ok, image = pcall(function()
					return Players:GetUserThumbnailAsync(result.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
				end)
				if ok and thisToken == searchToken then
					playerAvatar.Image = image
				end
			end)
		end)
	end)

	sendGiftButton.Activated:Connect(function()
		if not resolvedTargetUserId or not activeKind or not activeName then return end
		Net:RemoteEvent("RequestSendGift"):FireServer(activeKind, activeName, resolvedTargetUserId)
	end)

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then return end
		if isKnownGiftProductId(productId) then
			PopupController.Close(giftFrame)
		end
	end)
end

return GiftingController
