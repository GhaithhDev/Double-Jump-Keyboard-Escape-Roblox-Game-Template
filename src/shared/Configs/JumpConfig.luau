local JumpConfig = {}

JumpConfig.BaseJumps = 1
JumpConfig.MaxJumps = 10
JumpConfig.MaxLevel = 10

-- Jumps allowed per level: level N grants N total jumps this airborne cycle
-- (1 = a normal single jump, 2 = double jump, 3 = triple jump, ...), capped
-- at MaxJumps from MaxLevel (10) onward. Precomputed so individual levels
-- can be hand-tuned here without touching code.
JumpConfig.JumpsByLevel = {
	[1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5,
	[6] = 6, [7] = 7, [8] = 8, [9] = 9, [10] = 10,
}

JumpConfig.JUMP_COOLDOWN = .1

function JumpConfig.GetJumpsForLevel(level: number): number
	if level <= 1 then
		return JumpConfig.BaseJumps
	end
	if level >= JumpConfig.MaxLevel then
		return JumpConfig.MaxJumps
	end
	return JumpConfig.JumpsByLevel[level]
end

return JumpConfig
