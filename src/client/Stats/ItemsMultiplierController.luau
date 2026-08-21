local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local LocalPlayer = Players.LocalPlayer

local ItemsMultiplierController = {}

function ItemsMultiplierController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local label = playerGui:WaitForChild("Main"):WaitForChild("Stats"):WaitForChild("UpperContainer"):WaitForChild("LeftMultiplayer"):WaitForChild("Items Multiplier")

	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local itemsMultiplierValue = playerData:WaitForChild("ItemsMultiplier")

	local function update()
		label.Text = `Multiplier  x{NumberFormat.FormatDecimal(itemsMultiplierValue.Value)}  (Items)`
	end

	itemsMultiplierValue:GetPropertyChangedSignal("Value"):Connect(update)
	update()
end

return ItemsMultiplierController
