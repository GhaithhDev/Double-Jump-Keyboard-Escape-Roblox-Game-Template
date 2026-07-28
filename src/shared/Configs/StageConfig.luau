local StageConfig = {}

-- Extracted from the BillboardGui TextLabel on each
-- workspace/Decorations/Stages/Stage{N} platform.
StageConfig.Names = {
	[1] = "Starter",
	[2] = "Super Easy",
	[3] = "Easy",
	[4] = "Standard",
	[5] = "Intermediate",
	[6] = "Challenging",
	[7] = "Hard",
	[8] = "Advanced",
	[9] = "Veteran",
	[10] = "Elite",
	[11] = "Nightmare",
	[12] = "Insane",
	[13] = "Extreme",
	[14] = "Impossible",
	[15] = "Demonic",
	[16] = "Infernal",
	[17] = "Abyssal",
	[18] = "Cataclysmic",
	[19] = "Mythic",
	[20] = "Primal",
	[21] = "Arcane",
	[22] = "Cosmic",
	[23] = "Universal",
	[24] = "Multiversal",
	[25] = "Omniversal",
	[26] = "Transcendent",
}

function StageConfig.GetName(stage: number): string?
	return StageConfig.Names[stage]
end

return StageConfig
