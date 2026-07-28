local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local XpPopupConfig = require(ReplicatedStorage.Shared.Configs.XpPopupConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local LocalPlayer = Players.LocalPlayer

local XpPopup = {}

local lastPopupTime = 0
local lastXp = 0

local OFFSET_MAGNITUDES = { 0.001, 0.23 }
local BOUNCE_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local DRIFT_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local mainGui, popupTemplate

local function FadeOutDescendants(instance, tweenInfo)
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("ImageLabel") then
			TweenService:Create(descendant, tweenInfo, { ImageTransparency = 1 }):Play()
		elseif descendant:IsA("TextLabel") then
			TweenService:Create(descendant, tweenInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		elseif descendant:IsA("UIStroke") then
			TweenService:Create(descendant, tweenInfo, { Transparency = 1 }):Play()
		end
	end
end

local function SpawnPopup(amount: number, sizeMultiplier: number?, durationMultiplier: number?)
	local clone = popupTemplate:Clone()
	local plusAmountLabel = clone:FindFirstChild("PlusAmount")
	if plusAmountLabel then
		plusAmountLabel.Text = "+" .. NumberFormat.Format(amount)
	end

	if sizeMultiplier and sizeMultiplier ~= 1 then
		local scale = Instance.new("UIScale")
		scale.Scale = sizeMultiplier
		scale.Parent = clone
	end

	local driftInfo = DRIFT_INFO
	if durationMultiplier and durationMultiplier ~= 1 then
		driftInfo = TweenInfo.new(DRIFT_INFO.Time * durationMultiplier, DRIFT_INFO.EasingStyle, DRIFT_INFO.EasingDirection)
	end

	local basePosition = popupTemplate.Position
	local magnitude = OFFSET_MAGNITUDES[math.random(1, #OFFSET_MAGNITUDES)]
	local xDirection = (math.random(0, 1) == 0) and -1 or 1
	local xOffset = math.random(OFFSET_MAGNITUDES[1] * 100,OFFSET_MAGNITUDES[2] * 100) / 100 * xDirection
	local yOffset = -math.random(OFFSET_MAGNITUDES[1] * 100,OFFSET_MAGNITUDES[2] * 100) / 100
	yOffset -= .1
	local peakPosition = basePosition + UDim2.new(xOffset, 0, yOffset, 0)
	local driftPosition = peakPosition + UDim2.new(0, 0, magnitude * 0.5, 0)

	clone.Position = basePosition
	clone.Visible = true
	clone.Parent = mainGui

	local bounceTween = TweenService:Create(clone, BOUNCE_INFO, { Position = peakPosition })
	bounceTween:Play()
	bounceTween.Completed:Once(function()
		local driftTween = TweenService:Create(clone, driftInfo, { Position = driftPosition })
		driftTween:Play()
		FadeOutDescendants(clone, driftInfo)
		driftTween.Completed:Once(function()
			clone:Destroy()
		end)
	end)
end

-- Lets a caller that already knows it's showing a popup for a specific,
-- just-granted amount (e.gw. a ring claim) force it through regardless of the
-- cooldown. Also pre-advances lastXp by that amount so the automatic Xp
-- watcher below computes a 0 delta for the same replicated change and
-- doesn't spawn a second, duplicate popup for it.
function XpPopup.Spawn(amount: number, skipCooldown: boolean?, sizeMultiplier: number?, durationMultiplier: number?)
	if amount <= 0 then return end

	if not skipCooldown then
		local now = os.clock()
		if now - lastPopupTime < XpPopupConfig.PopupCooldown then return end
	end

	lastXp += amount
	lastPopupTime = os.clock()
	SpawnPopup(amount, sizeMultiplier, durationMultiplier)
end

function XpPopup.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	mainGui = playerGui:WaitForChild("Main")
	popupTemplate = mainGui:WaitForChild("+XpTemplate")

	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local xpValue = playerData:WaitForChild("Xp")

	lastXp = xpValue.Value
	xpValue:GetPropertyChangedSignal("Value"):Connect(function()
		local newXp = xpValue.Value
		local delta = newXp - lastXp
		lastXp = newXp
		if delta <= 0 then return end

		local now = os.clock()
		if now - lastPopupTime < XpPopupConfig.PopupCooldown then return end
		lastPopupTime = now

		SpawnPopup(delta)
	end)
end

return XpPopup
