local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PlusPercentXpConfig = require(ReplicatedStorage.Shared.Configs.PlusPercentXpConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local LocalPlayer = Players.LocalPlayer

local OPTION_NAMES = { "FirstOption", "SecondOption", "ThirdOption" }

local PlusPercentXpController = {}

function PlusPercentXpController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local feature = playerGui:WaitForChild("Main"):WaitForChild("Stats"):WaitForChild("PlusPercentXp")
	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local xpValue = playerData:WaitForChild("Xp")

	local tierLabels: { [string]: TextLabel } = {}

	for _, optionName in OPTION_NAMES do
		local option = feature:FindFirstChild(optionName)
		if not option then continue end

		local button = option:FindFirstChildOfClass("ImageButton")
		local tierLabel = option:FindFirstChild("TierLabel")

		if tierLabel and tierLabel:IsA("TextLabel") then
			tierLabels[optionName] = tierLabel
		end

		if button then
			button.Activated:Connect(function()
				Net:RemoteEvent("RequestPlusPercentXp"):FireServer(optionName)
			end)
		end
	end

	local function refreshPreviews()
		local currentXp = xpValue.Value
		for optionName, tierLabel in tierLabels do
			local percent = PlusPercentXpConfig[optionName]
			if percent then
				local bonus = math.floor(currentXp * percent)
				tierLabel.Text = `+{NumberFormat.Format(bonus)} Speed`
			end
		end
	end

	xpValue:GetPropertyChangedSignal("Value"):Connect(refreshPreviews)
	refreshPreviews()
end

return PlusPercentXpController
