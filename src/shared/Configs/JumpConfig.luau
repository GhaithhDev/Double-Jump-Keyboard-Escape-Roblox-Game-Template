local JumpConfig = {}

JumpConfig.BaseJumps = 1
JumpConfig.JUMP_COOLDOWN = .15

-- The full landing VFX package (ring/dust/thump/keycap effects/camera shake)
-- only fires once the player has chained at least this many extra jumps -
-- a single hop off a ledge shouldn't trigger the same impact as a big combo.
JumpConfig.MinJumpsForLandVfx = 2

-- Uncapped: level N grants N total jumps this airborne cycle (1 = a normal
-- single jump, 2 = double jump, 3 = triple jump, ...), scaling forever with
-- level rather than plateauing at some MaxLevel/MaxJumps ceiling.
function JumpConfig.GetJumpsForLevel(level: number): number
	return math.max(level, JumpConfig.BaseJumps)
end

return JumpConfig
