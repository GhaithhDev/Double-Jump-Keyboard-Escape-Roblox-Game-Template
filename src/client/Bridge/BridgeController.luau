--[[
	BridgeController

	Client half of the bridge hazard (see BridgeService for the server cycle).
	Timer display: renders the countdown on Bridge.Timer's SurfaceGui. The
	label is re-resolved lazily every tick because with StreamingEnabled the
	Timer part can be absent at boot, stream out mid-session, and come back
	as a brand-new instance.

	Keycap fade is handled entirely server-side now that keycap generation
	moved back to the server (BridgeService's GetPartsInPart pass sees them
	directly), so this controller no longer mirrors that cycle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BridgeConfig = require(ReplicatedStorage.Shared.Configs.BridgeConfig)

local UPDATE_INTERVAL = 0.05

local BridgeController = {}

local function formatTime(remaining: number): string
	remaining = math.max(remaining, 0)
	local whole = math.floor(remaining)
	local hundredths = math.floor((remaining - whole) * 100)
	return string.format("%d:%02d", whole, hundredths)
end

--------------------------------------------------------------------------
-- Timer label (lazily re-resolved, streaming-proof)
--------------------------------------------------------------------------

local cachedLabel: TextLabel? = nil

local function getTimerLabel(bridge: Instance): TextLabel?
	if cachedLabel and cachedLabel:IsDescendantOf(Workspace) then
		return cachedLabel
	end
	cachedLabel = nil

	local timer = bridge:FindFirstChild("Timer")
	local surfaceGui = timer and timer:FindFirstChild("SurfaceGui")
	local frame = surfaceGui and surfaceGui:FindFirstChild("Frame")
	local label = frame and frame:FindFirstChild("TextLabel")
	if label and label:IsA("TextLabel") then
		cachedLabel = label
	end
	return cachedLabel
end

--------------------------------------------------------------------------
-- Phase machine
--------------------------------------------------------------------------

-- Mirrors the server timeline in BridgeService.runCycle: PhaseStartTime is
-- stamped at cycle start, then Countdown -> Fading -> Gone (elapsed past
-- the full cycle still counts as Gone until the server re-stamps).
local function derivePhase(bridge: Instance): (string?, number)
	local phaseStart = bridge:GetAttribute("PhaseStartTime")
	if not phaseStart then
		return nil, 0
	end

	local elapsed = Workspace:GetServerTimeNow() - phaseStart
	if elapsed < BridgeConfig.CountdownDuration then
		return "Countdown", BridgeConfig.CountdownDuration - elapsed
	elseif elapsed < BridgeConfig.CountdownDuration + BridgeConfig.FadeDuration then
		return "Fading", 0
	end
	return "Gone", 0
end

function BridgeController.Start()
	task.spawn(function()
		local functional = Workspace:WaitForChild("Functional", 30)
		local bridge = functional and functional:WaitForChild("Bridge", 30)
		if not bridge then
			warn("BridgeController: Workspace.Functional.Bridge not found - skipping")
			return
		end

		while true do
			local phase, remaining = derivePhase(bridge)

			local textLabel = getTimerLabel(bridge)
			if textLabel and phase then
				textLabel.Text = if phase == "Countdown" then formatTime(remaining) else "Wait..."
			end

			task.wait(UPDATE_INTERVAL)
		end
	end)
end

return BridgeController
