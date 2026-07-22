--[[
	BridgeController

	Client half of the bridge hazard (see BridgeService for the server cycle).
	Everything here is derived locally from the bridge's PhaseStartTime
	attribute + BridgeConfig durations - no remotes:

	1. Timer display: renders the countdown on Bridge.Timer's SurfaceGui.
	   The label is re-resolved lazily every tick because with
	   StreamingEnabled the Timer part can be absent at boot, stream out
	   mid-session, and come back as a brand-new instance.

	2. Keycap fade: keycaps are generated client-side only (GenerateKeycaps),
	   so the server's GetPartsInPart fade pass can never see them - this
	   controller mirrors the same fade/uncollide/restore cycle for any
	   locally-generated keycap sitting inside the bridge's IncludeInFadeOut
	   zone. Server-replicated bridge geometry is excluded (the overlap query
	   Include-filters on the keycaps folder, which only GenerateKeycaps
	   writes to) so it isn't double-faded on top of the server's
	   ReplicatedTween.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BridgeConfig = require(ReplicatedStorage.Shared.Configs.BridgeConfig)

local UPDATE_INTERVAL = 0.05
-- New keycaps can only appear at GenerateKeycaps' RenderRate cadence (0.4s),
-- so re-scanning the fade zone every UPDATE_INTERVAL during Gone is wasted
-- work; the timer label is the only thing that needs the 0.05s tick.
local GONE_RESCAN_INTERVAL = 0.45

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
-- Client-side keycap fade cycle
--------------------------------------------------------------------------

type KeycapPartState = {
	Transparency: number,
	CanCollide: boolean,
	SurfaceGui: SurfaceGui?,
	GuiEnabled: boolean?,
	LabelTransparency: { [TextLabel]: number },
}

-- Keycap parts caught in the current cycle's fade, with their pre-fade
-- state for the restore. Parts can be destroyed mid-cycle by the keycap
-- render-distance loop, so every access guards on part.Parent.
local trackedParts: { [BasePart]: KeycapPartState } = {}

local function findTextLabels(gui: Instance): { TextLabel }
	local labels = {}
	for _, descendant in gui:GetDescendants() do
		if descendant:IsA("TextLabel") then
			table.insert(labels, descendant)
		end
	end
	return labels
end

-- Lazily resolved: keycaps are client-generated so the folder itself never
-- streams out, but it may not exist yet the first time a cycle runs.
local keycapsFolder: Instance? = nil

local function getKeycapsFolder(): Instance?
	if keycapsFolder and keycapsFolder.Parent then
		return keycapsFolder
	end
	local functional = Workspace:FindFirstChild("Functional")
	local spawns = functional and functional:FindFirstChild("Spawns")
	keycapsFolder = spawns and spawns:FindFirstChild("Keycaps")
	return keycapsFolder
end

local function collectKeycapParts(zone: BasePart): { BasePart }
	local folder = getKeycapsFolder()
	if not folder then
		return {}
	end
	-- Include filter on the keycaps folder: results are keycap parts by
	-- construction (only GenerateKeycaps writes there, and it tags every
	-- model KEYCAP), so no per-part ancestor/tag filtering is needed.
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	return Workspace:GetPartsInPart(zone, params)
end

-- Records the part's pre-fade state exactly once; returns false if it was
-- already tracked this cycle.
local function trackPart(part: BasePart): boolean
	if trackedParts[part] then
		return false
	end

	local surfaceGui = part:FindFirstChildOfClass("SurfaceGui")
	local labelTransparency = {}
	if surfaceGui then
		for _, label in findTextLabels(surfaceGui) do
			labelTransparency[label] = label.TextTransparency
		end
	end

	trackedParts[part] = {
		Transparency = part.Transparency,
		CanCollide = part.CanCollide,
		SurfaceGui = surfaceGui,
		GuiEnabled = surfaceGui and surfaceGui.Enabled,
		LabelTransparency = labelTransparency,
	}
	return true
end

local function fadeKeycaps(zone: BasePart)
	local tweenInfo = TweenInfo.new(BridgeConfig.FadeDuration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false)
	for _, part in collectKeycapParts(zone) do
		if trackPart(part) then
			TweenService:Create(part, tweenInfo, { Transparency = 1 }):Play()
			for label in trackedParts[part].LabelTransparency do
				TweenService:Create(label, tweenInfo, { TextTransparency = 1 }):Play()
			end
		end
	end
end

-- Runs on entering Gone AND every tick while Gone: newly regenerated
-- keycaps (the render-distance loop can destroy + recreate them mid-cycle)
-- get snapped straight to the faded state instead of appearing opaque on
-- an invisible bridge; already-tracked parts just get re-asserted, which
-- is idempotent.
local function applyGoneState(zone: BasePart)
	for _, part in collectKeycapParts(zone) do
		local isNew = trackPart(part)
		if isNew then
			part.Transparency = 1
			for label in trackedParts[part].LabelTransparency do
				label.TextTransparency = 1
			end
		end
		part.CanCollide = false
		local surfaceGui = trackedParts[part].SurfaceGui
		if surfaceGui then
			surfaceGui.Enabled = false
		end
	end
end

local function restoreKeycaps()
	for part, original in trackedParts do
		if part.Parent then
			part.Transparency = original.Transparency
			part.CanCollide = original.CanCollide
			if original.SurfaceGui then
				original.SurfaceGui.Enabled = original.GuiEnabled :: boolean
			end
			for label, transparency in original.LabelTransparency do
				label.TextTransparency = transparency
			end
		end
	end
	table.clear(trackedParts)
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

		local currentPhase: string? = nil
		-- Primed to the full interval so the first Gone tick after a phase
		-- change scans immediately - fresh keycaps must never sit opaque
		-- and collidable on an invisible bridge for a whole rescan window.
		local goneRescanAccumulator = GONE_RESCAN_INTERVAL
		while true do
			local phase, remaining = derivePhase(bridge)

			local textLabel = getTimerLabel(bridge)
			if textLabel and phase then
				textLabel.Text = if phase == "Countdown" then formatTime(remaining) else "Wait..."
			end

			-- IncludeInFadeOut is a BasePart, so it can be streamed out; the
			-- keycap fade just skips until it's locally available again (any
			-- keycaps that exist meanwhile get snapped by the Gone tick once
			-- the zone streams back in).
			local zone = bridge:FindFirstChild("IncludeInFadeOut")
			zone = if zone and zone:IsA("BasePart") then zone else nil

			if phase ~= currentPhase then
				currentPhase = phase
				goneRescanAccumulator = GONE_RESCAN_INTERVAL
				if phase == "Fading" and zone then
					fadeKeycaps(zone)
				elseif phase == "Countdown" then
					restoreKeycaps()
				end
			end

			if phase == "Gone" and zone then
				goneRescanAccumulator += UPDATE_INTERVAL
				if goneRescanAccumulator >= GONE_RESCAN_INTERVAL then
					goneRescanAccumulator = 0
					applyGoneState(zone)
				end
			end

			task.wait(UPDATE_INTERVAL)
		end
	end)
end

return BridgeController
