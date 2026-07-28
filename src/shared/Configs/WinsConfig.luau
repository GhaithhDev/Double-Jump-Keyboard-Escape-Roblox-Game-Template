local WinsConfig = {}

-- Placeholder values (stage * 100) until real per-stage rewards are provided.
WinsConfig.WinsByStage = {
	[1] = 1,
	[2] = 3,
	[3] = 10,
	[4] = 20,
	[5] = 50,
	[6] = 100,
	[7] = 150,
	[8] = 300,
	[9] = 500,
	[10] = 1000,
	[11] = 2500,
	[12] = 5000,
	[13] = 10_000,
	[14] = 15_000,
	[15] = 25_000,
	[16] = 35_000,
	[17] = 50_000,
	[18] = 75_000,
	[19] = 100_000,
	[20] = 125_000,
	[21] = 150_000,
	[22] = 200_000,
	[23] = 250_000,
	[24] = 300_000,
	[25] = 350_000,
	[26] = 400_000,
}

function WinsConfig.GetWinsForStage(stage: number): number?
	return WinsConfig.WinsByStage[stage] or WinsConfig.WinsByStage[tonumber(stage)]
end

return WinsConfig
