local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local JumpConfig = require(ReplicatedStorage.Shared.Configs.JumpConfig)

local LocalPlayer = Players.LocalPlayer

local JumpController = {}

local humanoid
local lastJumpRequestAt = 0
local levelValue
local jumpsLeftIndicator: TextLabel? = nil
local extraJumpsRemaining = 0
local totalExtraJumps = 0

-- "Extra" jumps are the mid-air ones beyond the normal grounded jump, which
-- Roblox's own PlayerModule/ControlModule already handles natively.
local function GetExtraJumpsForLevel(level: number): number
	print("player have this much extra jumps: " .. math.max(JumpConfig.GetJumpsForLevel(level) - 1, 0))
	return math.max(JumpConfig.GetJumpsForLevel(level), 0)
end

local function UpdateJumpsLeftIndicator()
	if not jumpsLeftIndicator then return end
	jumpsLeftIndicator.Text = `Jumps {extraJumpsRemaining} / {totalExtraJumps}`
end

local function ResetExtraJumps()
	totalExtraJumps = GetExtraJumpsForLevel(levelValue and levelValue.Value or 1)
	extraJumpsRemaining = totalExtraJumps
	UpdateJumpsLeftIndicator()
end

local function OnStateChanged(_, newState: Enum.HumanoidStateType)
	if newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running then
		ResetExtraJumps()
	end
end

-- JumpRequest fires for every jump-input method (keyboard, gamepad, mobile
-- button) regardless of ground/air state, so one hook covers every platform.
local function OnJumpRequest()
	if not humanoid then return end

	local state = humanoid:GetState()
	if state ~= Enum.HumanoidStateType.Freefall and state ~= Enum.HumanoidStateType.Jumping then
		return -- grounded jump is already handled natively by Roblox
	end
	if tick() - lastJumpRequestAt < JumpConfig.JUMP_COOLDOWN then
		return
	end
	lastJumpRequestAt = tick()
	print("player has " .. extraJumpsRemaining .. " remaining")
	if extraJumpsRemaining <= 0 then return end
	extraJumpsRemaining -= 1
	UpdateJumpsLeftIndicator()

	-- The standard "extra jump" trick: forcing the Jumping state again while
	-- airborne re-applies the humanoid's jump impulse.
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

local function HookCharacter(character: Model)
	humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid then return end

	ResetExtraJumps()
	humanoid.StateChanged:Connect(OnStateChanged)
end

function JumpController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	jumpsLeftIndicator = playerGui:WaitForChild("Main"):WaitForChild("Stats"):WaitForChild("JumpsLeftIndicator")

	local playerData = LocalPlayer:WaitForChild("PlayerData")
	levelValue = playerData:WaitForChild("Level")

	levelValue:GetPropertyChangedSignal("Value"):Connect(function()
		-- Only matters while grounded; if it changes mid-air the new count
		-- is picked up next time the player lands.
		if humanoid and humanoid:GetState() ~= Enum.HumanoidStateType.Freefall
			and humanoid:GetState() ~= Enum.HumanoidStateType.Jumping then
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
