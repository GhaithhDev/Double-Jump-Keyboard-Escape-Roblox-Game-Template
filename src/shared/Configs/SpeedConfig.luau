local SpeedConfig = {}

SpeedConfig.BaseWalkSpeed = 30
SpeedConfig.MaxWalkSpeed = 300
SpeedConfig.MaxLevel = 10

-- WalkSpeed granted per level, capped at MaxWalkSpeed from MaxLevel (10)
-- onward. Precomputed so individual levels can be hand-tuned here without
-- touching code (mirrors JumpConfig.JumpsByLevel).
SpeedConfig.SpeedByLevel = {
	[1] = 30, [2] = 33, [3] = 36, [4] = 39, [5] = 42,
	[6] = 45, [7] = 48, [8] = 51, [9] = 54, [10] = 60,
}

function SpeedConfig.GetSpeedForLevel(level: number): number
	if level <= 1 then
		return SpeedConfig.BaseWalkSpeed
	end
	if level >= SpeedConfig.MaxLevel then
		return SpeedConfig.MaxWalkSpeed
	end
	return SpeedConfig.SpeedByLevel[level]
end

return SpeedConfig
