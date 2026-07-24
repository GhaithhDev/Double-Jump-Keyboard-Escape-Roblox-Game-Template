-- GroundCrushEffect.lua
-- Call GroundCrushEffect(landedPart, playerCharacter) when a player lands on a surface.
-- Spawns shards in a ring around the player that blast outward, arc up, then fall and fade.

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- ═══════════════════════════════════════════════════
--  CONFIG  (tweak these to taste)
-- ═══════════════════════════════════════════════════
local CFG = {
	-- Shard count & layout
	ShardCount       = 14,        -- number of chunks blasted outward
	RingRadius       = 4.5,       -- how far from the character center they spawn

	-- Shard size  (random between min and max each axis)
	SizeMin          = Vector3.new(0.4, 0.3, 0.4),
	SizeMax          = Vector3.new(1.4, 0.9, 1.4),

	-- Launch physics
	OutwardSpeed     = 28,        -- studs/s radial velocity
	UpSpeed          = 18,        -- studs/s initial upward velocity
	SpeedVariance    = 0.25,      -- ±% randomness on speed  (0.25 = ±25 %)
	SpinMultiplier   = 720,       -- max degrees of random spin during flight

	-- Timing
	RiseTime         = 0.35,      -- seconds to reach peak
	FallTime         = 0.55,      -- seconds to fall back / disappear
	StaggerMax       = 0.08,      -- max seconds of random spawn delay per shard

	-- Dust ring (flat discs that expand & fade)
	DustCount        = 8,
	DustStartSize    = Vector3.new(1, 0.12, 1),
	DustEndScale     = 5,         -- how many times wider the dust grows
	DustFadeTime     = 0.55,

	-- Central shockwave disc
	ShockwaveEnabled = true,
	ShockwaveColor   = Color3.fromRGB(220, 200, 160),
	ShockwaveTime    = 0.4,

	-- Impact crater ring (thin ring part that briefly flashes)
	CraterEnabled    = true,
	CraterColor      = Color3.fromRGB(180, 140, 100),
	CraterTime       = 0.3,
}
-- ═══════════════════════════════════════════════════

-- Tiny helper: lerp a Vector3
local function lerpV3(a, b, t)
	return a + (b - a) * t
end

-- Random float between lo and hi
local function randF(lo, hi)
	return lo + math.random() * (hi - lo)
end

-- Random Vector3 component-wise between two Vector3 bounds
local function randV3(vMin, vMax)
	return Vector3.new(
		randF(vMin.X, vMax.X),
		randF(vMin.Y, vMax.Y),
		randF(vMin.Z, vMax.Z)
	)
end

-- ─────────────────────────────────────────────────
--  spawnShockwave  –  quick flat disc that expands
-- ─────────────────────────────────────────────────
local function spawnShockwave(origin, material, color)
	local disc = Instance.new("Part")
	disc.Anchored      = true
	disc.CanCollide    = false
	disc.CastShadow    = false
	disc.Material      = Enum.Material.SmoothPlastic
	disc.Color         = CFG.ShockwaveColor
	disc.Size          = Vector3.new(1.5, 0.08, 1.5)
	disc.CFrame        = CFrame.new(origin)
	disc.Parent        = workspace

	local goal = {
		Size  = Vector3.new(CFG.RingRadius * 2.6, 0.04, CFG.RingRadius * 2.6),
		Color = Color3.fromRGB(230, 215, 180),
	}
	local info = TweenInfo.new(CFG.ShockwaveTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tw = TweenService:Create(disc, info, goal)

	-- fade transparency separately
	local fadeInfo = TweenInfo.new(CFG.ShockwaveTime, Enum.EasingStyle.Linear)
	local fadeTw   = TweenService:Create(disc, fadeInfo, { Transparency = 1 })

	tw:Play()
	fadeTw:Play()
	Debris:AddItem(disc, CFG.ShockwaveTime + 0.1)
end

-- ─────────────────────────────────────────────────
--  spawnCraterRing  –  thin ring outline
-- ─────────────────────────────────────────────────
local function spawnCraterRing(origin)
	-- We fake a ring with 12 thin stretched parts arranged in a circle
	local ringRadius = CFG.RingRadius * 0.85
	local segCount   = 12
	local folder     = Instance.new("Folder", workspace)
	folder.Name      = "CraterRing"
	Debris:AddItem(folder, CFG.CraterTime + 0.15)

	for i = 1, segCount do
		local angle = (i / segCount) * math.pi * 2
		local x     = math.cos(angle) * ringRadius
		local z     = math.sin(angle) * ringRadius

		local seg = Instance.new("Part")
		seg.Anchored    = true
		seg.CanCollide  = false
		seg.CastShadow  = false
		seg.Material    = Enum.Material.SmoothPlastic
		seg.Color       = CFG.CraterColor
		seg.Size        = Vector3.new(0.18, 0.12, ringRadius * 0.55)
		seg.CFrame      = CFrame.new(origin + Vector3.new(x, 0.05, z))
			* CFrame.Angles(0, angle + math.pi / 2, 0)
		seg.Transparency = 0.15
		seg.Parent       = folder

		local info = TweenInfo.new(CFG.CraterTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(seg, info, {
			Transparency = 1,
			Size = Vector3.new(0.08, 0.06, ringRadius * 0.6),
		}):Play()
	end
end

-- ─────────────────────────────────────────────────
--  spawnDustPuff  –  flat expanding discs
-- ─────────────────────────────────────────────────
local function spawnDustPuffs(origin, material, color)
	for i = 1, CFG.DustCount do
		local angle  = (i / CFG.DustCount) * math.pi * 2 + randF(-0.3, 0.3)
		local radius = randF(0.6, CFG.RingRadius * 0.7)
		local pos    = origin + Vector3.new(math.cos(angle) * radius, 0.06, math.sin(angle) * radius)

		local dust = Instance.new("Part")
		dust.Anchored     = true
		dust.CanCollide   = false
		dust.CastShadow   = false
		dust.Material     = Enum.Material.SmoothPlastic
		dust.Color        = color:Lerp(Color3.new(1,1,1), 0.4)
		dust.Size         = CFG.DustStartSize
		dust.Transparency = 0.35
		dust.CFrame       = CFrame.new(pos)
		dust.Parent       = workspace

		local endSize = CFG.DustStartSize * CFG.DustEndScale
		local info    = TweenInfo.new(CFG.DustFadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(dust, info, {
			Size         = endSize,
			Transparency = 1,
		}):Play()

		Debris:AddItem(dust, CFG.DustFadeTime + 0.1)
	end
end

-- ─────────────────────────────────────────────────
--  spawnShard  –  one flying chunk
-- ─────────────────────────────────────────────────
local function spawnShard(origin, angle, material, color)
	-- Slight random perturbation so no two shards look identical
	local speed    = CFG.OutwardSpeed * randF(1 - CFG.SpeedVariance, 1 + CFG.SpeedVariance)
	local upSpeed  = CFG.UpSpeed      * randF(0.7, 1.3)
	local riseTime = CFG.RiseTime     * randF(0.85, 1.15)
	local fallTime = CFG.FallTime     * randF(0.85, 1.15)

	-- Radial direction (horizontal)
	local dirX = math.cos(angle)
	local dirZ = math.sin(angle)

	-- Spawn position: on the surface, slightly inward of ring
	local spawnRadius = CFG.RingRadius * randF(0.55, 0.85)
	local spawnPos    = origin + Vector3.new(dirX * spawnRadius, 0.1, dirZ * spawnRadius)

	local shard = Instance.new("Part")
	shard.Anchored    = true
	shard.CanCollide  = false
	shard.CastShadow  = false
	shard.Material    = material
	shard.Color       = color
	shard.Size        = randV3(CFG.SizeMin, CFG.SizeMax)
	shard.CFrame      = CFrame.new(spawnPos)
		* CFrame.Angles(randF(0, math.pi * 2), randF(0, math.pi * 2), randF(0, math.pi * 2))
	shard.Parent      = workspace

	-- Target peak position
	local peakRadius = CFG.RingRadius * randF(1.1, 1.6)
	local peakPos    = origin + Vector3.new(
		dirX * peakRadius,
		upSpeed * riseTime * 0.5,   -- rough arc peak
		dirZ * peakRadius
	)

	-- Target land position (beyond peak, back to surface level)
	local landRadius = peakRadius * randF(1.1, 1.4)
	local landPos    = origin + Vector3.new(dirX * landRadius, 0, dirZ * landRadius)

	-- Random spin
	local spinX = math.rad(randF(-CFG.SpinMultiplier, CFG.SpinMultiplier))
	local spinY = math.rad(randF(-CFG.SpinMultiplier, CFG.SpinMultiplier))
	local spinZ = math.rad(randF(-CFG.SpinMultiplier, CFG.SpinMultiplier))

	-- ── Phase 1: RISE ──
	local riseInfo = TweenInfo.new(riseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local riseTw = TweenService:Create(shard, riseInfo, {
		CFrame = CFrame.new(peakPos) * CFrame.Angles(spinX * 0.4, spinY * 0.4, spinZ * 0.4),
	})

	-- ── Phase 2: FALL + FADE ──
	local fallInfo = TweenInfo.new(fallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local fallTw = TweenService:Create(shard, fallInfo, {
		CFrame       = CFrame.new(landPos) * CFrame.Angles(spinX, spinY, spinZ),
		Transparency = 1,
		Size         = shard.Size * 0.2,
	})

	-- Chain: rise → fall
	riseTw.Completed:Connect(function()
		fallTw:Play()
	end)
	riseTw:Play()

	Debris:AddItem(shard, riseTime + fallTime + 0.2)
end

-- ═══════════════════════════════════════════════════
--  MAIN PUBLIC FUNCTION
--  landedPart      : the BasePart the player landed on
--  playerCharacter : the player's Character model
-- ═══════════════════════════════════════════════════
local function GroundCrushEffect(landedPart, playerCharacter)
	-- Validate inputs
	if not landedPart or not landedPart:IsA("BasePart") then return end
	if not playerCharacter then return end

	local hrp = playerCharacter:FindFirstChild("HumanoidRootPart") or playerCharacter
	if not hrp then return end

	-- The effect origin sits on the surface directly below the HRP
	local origin = Vector3.new(hrp.Position.X, landedPart.Position.Y + landedPart.Size.Y / 2, hrp.Position.Z)

	local material = landedPart.Material
	local color    = landedPart.Color

	-- ① Shockwave disc
	if CFG.ShockwaveEnabled then
		spawnShockwave(origin, material, color)
	end

	-- ② Crater ring outline
	if CFG.CraterEnabled then
		spawnCraterRing(origin)
	end

	-- ③ Dust puffs
	spawnDustPuffs(origin, material, color)

	-- ④ Flying shards (staggered so they don't all pop at once)
	for i = 1, CFG.ShardCount do
		local angle   = ((i - 1) / CFG.ShardCount) * math.pi * 2 + randF(-0.15, 0.15)
		local stagger = randF(0, CFG.StaggerMax)

		task.delay(stagger, function()
			spawnShard(origin, angle, material, color)
		end)
	end
end

return GroundCrushEffect