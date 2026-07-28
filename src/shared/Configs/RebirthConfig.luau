local RebirthConfig = {}

export type Tier = {
	RequiredLevel: number,
	Multiplier: number,
}

-- Tiers[N] = requirement/reward for performing the Nth rebirth (going from
-- Rebirths = N-1 to Rebirths = N requires reaching RequiredLevel). Add more
-- entries to extend progression - no other code needs to change.
-- RequiredLevel ramps gently at first (5/10/15/20) then accelerates, topping
-- out at Level 400 for the 20th (max) rebirth - far past the Level 10 jump
-- cap (JumpConfig), but far short of what the uncapped XP->Level curve
-- (LevelConfig) could otherwise demand.
-- Placeholder balance curve (tunable).
RebirthConfig.Tiers = {
	[1] = { RequiredLevel = 10, Multiplier = 1.5 },
	[2] = { RequiredLevel = 15, Multiplier = 2 },
	[3] = { RequiredLevel = 20, Multiplier = 2.5 },
	[4] = { RequiredLevel = 25, Multiplier = 3 },
	[5] = { RequiredLevel = 30, Multiplier = 3.5 },
	[6] = { RequiredLevel = 35, Multiplier = 4 },
	[7] = { RequiredLevel = 40, Multiplier = 4.5 },
	[8] = { RequiredLevel = 45, Multiplier = 5 },
	[9] = { RequiredLevel = 50, Multiplier = 5.5 },
	[10] = { RequiredLevel = 60, Multiplier = 6 },
	[11] = { RequiredLevel = 70, Multiplier = 6.5 },
	[12] = { RequiredLevel = 80, Multiplier = 7 },
	[13] = { RequiredLevel = 90, Multiplier = 7.5 },
	[14] = { RequiredLevel = 100, Multiplier = 8 },
	[15] = { RequiredLevel = 110, Multiplier = 8.5 },
	[16] = { RequiredLevel = 120, Multiplier = 9 },
	[17] = { RequiredLevel = 130, Multiplier = 10 },
	[18] = { RequiredLevel = 140, Multiplier = 12 },
	[19] = { RequiredLevel = 150, Multiplier = 14 },
	[20] = { RequiredLevel = 160, Multiplier = 16 },
} :: { [number]: Tier }

local maxDefinedTier = 0
for tierNumber in RebirthConfig.Tiers do
	maxDefinedTier = math.max(maxDefinedTier, tierNumber)
end

-- Returns the requirement/reward for a given rebirth number. Beyond the
-- highest defined tier, the last tier is reused indefinitely (multiplier
-- growth plateaus, but rebirthing never gets blocked).
function RebirthConfig.GetTier(rebirthNumber: number): Tier?
	return RebirthConfig.Tiers[rebirthNumber] or RebirthConfig.Tiers[maxDefinedTier]
end

-- The multiplier a player currently benefits from, based on completed rebirths.
function RebirthConfig.GetMultiplierForRebirths(rebirths: number): number
	if rebirths <= 0 then return 1 end
	local tier = RebirthConfig.GetTier(rebirths)
	return tier and tier.Multiplier or 1
end

return RebirthConfig
