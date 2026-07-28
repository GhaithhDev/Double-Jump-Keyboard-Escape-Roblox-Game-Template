local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local SoundService = game:GetService("SoundService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)
local XpPopup = require(Players.LocalPlayer.PlayerScripts.Client.Level.XpPopup)

local RingClaimSound = SoundService.SFX.Sparkle

-- A ring claim is a much bigger, rarer reward than a single press - its popup
-- should read as a standout event rather than blend in with the small +1s.
local CLAIM_POPUP_SIZE_MULTIPLIER = 1.5
local CLAIM_POPUP_DURATION_MULTIPLIER = 2

local RingsController = {}

-- Each ring model has its status text pre-authored twice (one SurfaceGui per
-- visible face) on this sibling mesh part - not on the Hitbox itself.
local TORUS_NAME = "Meshes/Rings2_Torus.002"

local NOT_READY_COLOR = Color3.fromRGB(49, 49, 49)
local NOT_READY_TRANSPARENCY = 0

type RingEntry = {
	Torus: BasePart,
	Labels: { TextLabel },
	OriginalColor: Color3,
	OriginalTransparency: number,
}

local trackedRings: { [BasePart]: RingEntry } = {}

local function buildRingEntry(ring: BasePart): RingEntry?
	-- The torus mesh is a sibling of Hitbox under the same streamed-in Model,
	-- but can still land a frame or two after Hitbox itself - give it a short
	-- grace period instead of failing outright on a still-replicating ring.
	local torus = ring.Parent and ring.Parent:WaitForChild(TORUS_NAME, 1)
	if not torus then
		warn(`RingsController: {ring:GetFullName()} has no sibling {TORUS_NAME}`)
		return nil
	end

	local labels = {}
	for _, gui in torus:GetChildren() do
		if gui:IsA("SurfaceGui") then
			local frame = gui:FindFirstChild("Frame")
			local label = frame and frame:FindFirstChild("TextLabel")
			if label and label:IsA("TextLabel") then
				table.insert(labels, label)
			end
		end
	end

	if #labels == 0 then
		warn(`RingsController: {torus:GetFullName()} has no SurfaceGui/Frame/TextLabel`)
		return nil
	end

	return {
		Torus = torus,
		Labels = labels,
		OriginalColor = torus.Color,
		OriginalTransparency = torus.Transparency,
	}
end

local function refreshRing(ring: BasePart)
	local entry = trackedRings[ring]
	if not entry then return end

	local state = Net:Invoke("GetRingState", ring)
	if not state or not trackedRings[ring] then return end

	local text = state.Ready and `+{NumberFormat.Format(state.Xp)} Speed` or `Ready in {TimeFormat.Format(state.SecondsLeft)}`
	for _, label in entry.Labels do
		label.Text = text
	end

	entry.Torus.Color = state.Ready and entry.OriginalColor or NOT_READY_COLOR
	entry.Torus.Transparency = state.Ready and entry.OriginalTransparency or NOT_READY_TRANSPARENCY
end

local function onRingAdded(ring: Instance)
	if not ring:IsA("BasePart") then return end
	local entry = buildRingEntry(ring)
	if not entry then return end

	trackedRings[ring] = entry
	task.spawn(refreshRing, ring)
end

local function onRingRemoved(ring: Instance)
	trackedRings[ring] = nil
end

function RingsController.Start()
	for _, ring in CollectionService:GetTagged(Tags.RingHitbox) do
		onRingAdded(ring)
	end

	CollectionService:GetInstanceAddedSignal(Tags.RingHitbox):Connect(onRingAdded)
	CollectionService:GetInstanceRemovedSignal(Tags.RingHitbox):Connect(onRingRemoved)

	Net:Connect("RingClaimed", function(ring: BasePart, amount: number)
		SoundUtils.PlayLocalSound(RingClaimSound)
		XpPopup.Spawn(amount, true, CLAIM_POPUP_SIZE_MULTIPLIER, CLAIM_POPUP_DURATION_MULTIPLIER)
		if trackedRings[ring] then
			task.spawn(refreshRing, ring)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			for ring in trackedRings do
				task.spawn(refreshRing, ring)
			end
		end
	end)
end

return RingsController
