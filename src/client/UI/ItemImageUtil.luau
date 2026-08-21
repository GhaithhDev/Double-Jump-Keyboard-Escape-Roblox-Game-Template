--[[
	ItemImageUtil

	Item Shop item images are looked up from ItemsConfig.Items[*].Image (a
	plain rbxassetid:// string) - not from any dedicated image-asset folder.
	Aspect ratio is handled uniformly via ScaleType.Fit (letterboxes instead
	of stretching) rather than per-item Size/UIAspectRatioConstraint tuning,
	so adding a new item never needs any image-specific setup beyond the one
	ItemsConfig entry.

	Single source of truth for this so it can't drift between the 3 places
	that render an item's picture (Item Shop, Inventory, Gift frame).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemsConfig = require(ReplicatedStorage.Shared.Configs.ItemsConfig)

local ItemImageUtil = {}

-- Sets imageLabel to display sourceImageId (a rbxassetid:// string) at the
-- correct aspect ratio. No-ops (leaving imageLabel untouched) if there's no
-- image to apply.
function ItemImageUtil.Apply(imageLabel: ImageLabel, sourceImageId: string?)
	if not sourceImageId or sourceImageId == "" then return end

	imageLabel.Image = sourceImageId
	imageLabel.ScaleType = Enum.ScaleType.Fit
end

-- Looks the item up in ItemsConfig by name and applies its Image - the one
-- and only way any controller should resolve an Item Shop item's picture.
function ItemImageUtil.ApplyItemImage(imageLabel: ImageLabel, itemName: string)
	local item = ItemsConfig.GetItem(itemName)
	ItemImageUtil.Apply(imageLabel, item and item.Image)
end

return ItemImageUtil
