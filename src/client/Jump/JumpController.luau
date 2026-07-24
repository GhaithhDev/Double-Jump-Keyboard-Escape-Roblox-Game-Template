local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local JumpConfig = require(ReplicatedStorage.Shared.Configs.JumpConfig)
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local LocalPlayer = Players.LocalPlayer

local AnimationController = require(LocalPlayer.PlayerScripts.Client.Animation.AnimationController)

local JumpController = {}

local humanoid
local character: Model? = nil
local lastJumpRequestAt = 0
local levelValue
local jumpsLeftIndicator: TextLabel? = nil
local defaultIndicatorColor: Color3 = Color3.new(1, 1, 1)
local extraJumpsRemaining = 0
local totalExtraJumps = 0
local firstJump = true

local JUMP_VFX_LIFETIME = 0.3
local ZERO_JUMPS_COLOR = Color3.fromRGB(255, 60, 60)
local SHAKE_ROTATION = 10
local SHAKE_STEP_TIME = 0.045

-- "Extra" jumps are the mid-air ones beyond the normal grounded jump, which
-- Roblox's own PlayerModule/ControlModule already handles natively.
local function GetExtraJumpsForLevel(level: number): number
	return math.max(JumpConfig.GetJumpsForLevel(level), 0)
end

local function UpdateJumpsLeftIndicator()
	if not jumpsLeftIndicator then
		return
	end
	jumpsLeftIndicator.Text = `Jumps {extraJumpsRemaining}/{totalExtraJumps}`
	jumpsLeftIndicator.TextColor3 = extraJumpsRemaining <= 0 and ZERO_JUMPS_COLOR or defaultIndicatorColor
end

-- Quick left-right-center punch so every extra jump used reads as an impact,
-- not just a silently ticking-down number.
local function ShakeJumpsIndicator()
	if not jumpsLeftIndicator then
		return
	end

	local baseRotation = 0
	local rightTween = TweenService:Create(
		jumpsLeftIndicator,
		TweenInfo.new(SHAKE_STEP_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Rotation = baseRotation + SHAKE_ROTATION }
	)
	rightTween:Play()
	rightTween.Completed:Once(function()
		local leftTween = TweenService:Create(
			jumpsLeftIndicator,
			TweenInfo.new(SHAKE_STEP_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Rotation = baseRotation - SHAKE_ROTATION }
		)
		leftTween:Play()
		leftTween.Completed:Once(function()
			TweenService:Create(
				jumpsLeftIndicator,
				TweenInfo.new(SHAKE_STEP_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Rotation = baseRotation }
			):Play()
		end)
	end)
end

local function ResetExtraJumps()
	totalExtraJumps = GetExtraJumpsForLevel(levelValue and levelValue.Value or 1)
	extraJumpsRemaining = totalExtraJumps
	UpdateJumpsLeftIndicator()
	firstJump = true
end

local function PlayJumpAnimation()
	AnimationController.Play(
		character,
		"FrontFlip",
		false,
		Enum.AnimationPriority.Action,
		nil,
		nil,
		AnimationsConfig.PlaybackSpeeds.FrontFlip
	)
end

local function RequestPlayJumpVfx()
	Net:RemoteEvent("RequestPlayJumpVfx"):FireServer(JUMP_VFX_LIFETIME)
end

local function RequestPlayLandVfx()
	Net:RemoteEvent("RequestPlayLandVfx"):FireServer()
end

local function OnStateChanged(_, newState: Enum.HumanoidStateType)
	if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
		-- Read before ResetExtraJumps() below wipes extraJumpsRemaining back to full.
		local jumpsUsed = totalExtraJumps - extraJumpsRemaining
		if jumpsUsed >= JumpConfig.MinJumpsForLandVfx then
			RequestPlayLandVfx()
		end
		ResetExtraJumps()
	end
end

-- JumpRequest fires for every jump-input method (keyboard, gamepad, mobile
-- button) regardless of ground/air state, so one hook covers every platform.
local function OnJumpRequest()
	if not humanoid then
		return
	end

	local state = humanoid:GetState()
	if state ~= Enum.HumanoidStateType.Freefall and state ~= Enum.HumanoidStateType.Jumping then
		return -- grounded jump is already handled natively by Roblox
	end

	if tick() - lastJumpRequestAt < JumpConfig.JUMP_COOLDOWN then
		return
	end
	if extraJumpsRemaining <= 0 then
		return
	end

	if not firstJump then
		extraJumpsRemaining -= 1
	end
	if not firstJump then
		SoundUtils.PlayLocalSound(SoundService.SFX.JumpSound)
		PlayJumpAnimation()
		RequestPlayJumpVfx()
		UpdateJumpsLeftIndicator()
		ShakeJumpsIndicator()
	end
	firstJump = false

	lastJumpRequestAt = tick()
	

	-- The standard "extra jump" trick: forcing the Jumping state again while
	-- airborne re-applies the humanoid's jump impulse.
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

local function HookCharacter(newCharacter: Model)
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid", 5)
	if not humanoid then
		return
	end

	ResetExtraJumps()
	humanoid.StateChanged:Connect(OnStateChanged)
end

function JumpController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local indicatorLabel =
		playerGui:WaitForChild("Main"):WaitForChild("Stats"):WaitForChild("JumpsLeftIndicator") :: TextLabel
	defaultIndicatorColor = indicatorLabel.TextColor3

	-- JumpsLeftIndicator is normally a direct child of a UIListLayout-managed
	-- Frame, which keeps overriding its Position every layout pass and fights
	-- the shake tween. Give it its own fixed slot in the list and rotate the
	-- label as a grandchild instead, fully outside the list layout's reach.
	local stats = indicatorLabel.Parent :: Instance
	local slot = Instance.new("Frame")
	slot.Name = "JumpsLeftIndicatorSlot"
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.LayoutOrder = indicatorLabel.LayoutOrder
	slot.Size = indicatorLabel.Size
	slot.Parent = stats

	indicatorLabel.Size = UDim2.fromScale(1, 1)
	indicatorLabel.Position = UDim2.fromScale(0.5, 0.5)
	indicatorLabel.Parent = slot

	jumpsLeftIndicator = indicatorLabel

	local playerData = LocalPlayer:WaitForChild("PlayerData")
	levelValue = playerData:WaitForChild("Level")

	levelValue:GetPropertyChangedSignal("Value"):Connect(function()
		-- Only matters while grounded; if it changes mid-air the new count
		-- is picked up next time the player lands.
		if
			humanoid
			and humanoid:GetState() ~= Enum.HumanoidStateType.Freefall
			and humanoid:GetState() ~= Enum.HumanoidStateType.Jumping
		then
			ResetExtraJumps()
		end
	end)

	LocalPlayer.CharacterAdded:Connect(HookCharacter)
	if LocalPlayer.Character then
		HookCharacter(LocalPlayer.Character)
	end

	UserInputService.JumpRequest:Connect(OnJumpRequest)
end

return JumpController
