local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)
local GroundCrushEffect = require(ReplicatedStorage.Shared.Packages.GroundCrush)
local PressKeycaps = require(ReplicatedStorage.Shared.Modules.Keyboard.PressKeycaps)
local KeycapsConfigs = require(ReplicatedStorage.Shared.Configs.KeycapConfigs)

local LocalPlayer = Players.LocalPlayer

local CameraShakeController = require(LocalPlayer.PlayerScripts.Client.Camera.CameraShakeController)

local JUMP_VFX_FOLDER = ReplicatedStorage.Shared.Assets.VFX.Jump
local DEFAULT_EMIT_COUNT = 20
local CLEANUP_DELAY = 2 -- comfortably past every Jump VFX template's Lifetime (<= 0.8s)

-- "GroundSmash" (SoundService.SFX)
local LAND_THUMP_SOUND_ID = "rbxassetid://102973039996139"
local LAND_RING_DURATION = 0.35
local LAND_DUST_LIFETIME = 1
local LAND_SHAKE_INTENSITY = 0.2
local LAND_SHAKE_DURATION = 0.25

local LETTER_POP_DURATION = 0.6

local VFXController = {}

-- "Legs" position: HumanoidRootPart lowered by HipHeight + half its own
-- height - lands right around the feet regardless of R15/R6 rig differences,
-- no raycast needed for a one-shot burst effect.
local function getLegsPosition(character: Model): Vector3?
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then return nil end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hipHeight = humanoid and humanoid.HipHeight or 2

	local position = rootPart.Position
	return Vector3.new(position.X, position.Y - hipHeight - rootPart.Size.Y / 2, position.Z)
end

-- Each template's ParticleEmitters may carry an "EmitCount" attribute (the
-- VFX pack's own authoring convention) specifying how many particles a
-- single burst should emit; falls back to a sane default if absent.
local function playTemplate(template: Instance, position: Vector3, lifeTime)
	local clone = template:Clone()
	clone.CFrame = CFrame.new(position)
	clone.Parent = workspace

	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant:Emit(descendant:GetAttribute("EmitCount") or DEFAULT_EMIT_COUNT)
		end
	end

	Debris:AddItem(clone, lifeTime or CLEANUP_DELAY)
end

local function onPlayJumpVfx(character: Model, lifeTime: number)
	local position = getLegsPosition(character)
	if not position then return end

	for _, template in JUMP_VFX_FOLDER:GetChildren() do
		playTemplate(template, position, lifeTime)
	end
end

-- No pre-made "landing" VFX asset exists (unlike VFX.Jump), so the smash is
-- built procedurally: an expanding/fading ring + a dust burst using Roblox's
-- built-in smoke texture (no asset upload needed).
local function playLandRing(position: Vector3)
	local ring = Instance.new("Part")
	ring.Name = "LandSmashRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(200, 190, 170)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Size = Vector3.new(0.2, 1, 1)
	ring.Transparency = 0.2
	ring.Parent = workspace

	TweenService:Create(
		ring,
		TweenInfo.new(LAND_RING_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.2, 10, 10), Transparency = 1 }
	):Play()

	Debris:AddItem(ring, LAND_RING_DURATION)
end

local function playLandDust(position: Vector3)
	local dustPart = Instance.new("Part")
	dustPart.Name = "LandSmashDust"
	dustPart.Anchored = true
	dustPart.CanCollide = false
	dustPart.CanQuery = false
	dustPart.Transparency = 1
	dustPart.Size = Vector3.new(0.2, 0.2, 0.2)
	dustPart.CFrame = CFrame.new(position)
	dustPart.Parent = workspace

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(160, 150, 130))
	dust.Lifetime = NumberRange.new(0.4, 0.7)
	dust.Speed = NumberRange.new(4, 8)
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.Size = NumberSequence.new(1.5, 0)
	dust.Transparency = NumberSequence.new(0.2, 1)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Rate = 0
	dust.Parent = dustPart

	dust:Emit(25)
	Debris:AddItem(dustPart, LAND_DUST_LIFETIME)
end

-- A fresh, fully-saturated random hue each landing so the ripple doesn't
-- always read as the same blue.
local function getRandomLandColor(): Color3
	return Color3.fromHSV(math.random(), 0.75, 1)
end

-- GroundCrushEffect needs the actual BasePart landed on (for its surface
-- height/material/color) - a straight raycast down from the root part finds
-- it without needing the server to tell us what's underfoot.
local function getLandedPart(character: Model): BasePart?
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then return nil end

	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { character }

	local result = workspace:Raycast(rootPart.Position, Vector3.new(0, -50, 0), raycastParams)
	return result and result.Instance
end

-- Big fading letter, read straight off the keycap's own Decal (GenerateKeycaps
-- clones the decal template whose Name IS the letter onto PrimaryPart), floating
-- up from the keycap you actually landed on.
local function playKeycapLetterPop(keycap: Model)
	local primaryPart = keycap.PrimaryPart
	if not primaryPart then return end

	local sourceDecal = primaryPart:FindFirstChildOfClass("Decal")
	local letter = (sourceDecal and sourceDecal.Name) or "?"

	local anchor = Instance.new("Part")
	anchor.Name = "KeycapLetterPopAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = primaryPart.CFrame
	anchor.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "KeycapLetterPop"
	billboard.Adornee = anchor
	billboard.Size = UDim2.fromScale(3, 3)
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = letter
	label.TextColor3 = Color3.fromRGB(255, 230, 120)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Parent = billboard

	TweenService:Create(
		billboard,
		TweenInfo.new(LETTER_POP_DURATION, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ StudsOffset = Vector3.new(0, 5, 0), Size = UDim2.fromScale(5, 5) }
	):Play()
	TweenService:Create(
		label,
		TweenInfo.new(LETTER_POP_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()

	Debris:AddItem(anchor, LETTER_POP_DURATION + 0.1)
end

local function onPlayLandVfx(character: Model)
	local position = getLegsPosition(character)
	if not position then return end

	playLandRing(position)
	playLandDust(position)
	SoundUtils.PlayProximitySound(position, LAND_THUMP_SOUND_ID)

	local landedPart = getLandedPart(character)
	if landedPart then
		GroundCrushEffect(landedPart, character)
	end

	-- Search a hitbox around the landing spot (the same PressHitboxSize used
	-- for normal keycap-press detection) instead of requiring the raycast to
	-- have hit a keycap exactly - the player doesn't need to land pixel-
	-- perfect on one for the keycap effects to trigger.
	local nearbyKeycaps = PressKeycaps.GetOverlappingKeycaps(character)
	if #nearbyKeycaps > 0 then
		local primaryKeycap = nearbyKeycaps[1]
		local closestDistance = (primaryKeycap:GetPivot().Position - position).Magnitude
		for _, candidate in nearbyKeycaps do
			local distance = (candidate:GetPivot().Position - position).Magnitude
			if distance < closestDistance then
				primaryKeycap = candidate
				closestDistance = distance
			end
		end

		PressKeycaps.PlaySlam(
			primaryKeycap,
			KeycapsConfigs.LandSlamDepthMultiplier,
			KeycapsConfigs.LandSlamDownTime,
			KeycapsConfigs.LandSlamUpTime
		)
		PressKeycaps.PlayRipple(primaryKeycap)
		playKeycapLetterPop(primaryKeycap)
		PressKeycaps.PlayColorInfection(nearbyKeycaps, getRandomLandColor())
	end

	-- Camera shake only makes sense for the player who actually landed.
	if character == LocalPlayer.Character then
		CameraShakeController.Shake(LAND_SHAKE_INTENSITY, LAND_SHAKE_DURATION)
	end
end

function VFXController.Start()
	Net:Connect("PlayJumpVfx", onPlayJumpVfx)
	Net:Connect("PlayLandVfx", onPlayLandVfx)
end

return VFXController
