local RingsConfig = {}

RingsConfig.CooldownSeconds = 90

-- Bonus is a percent of the XP needed for the player's next level, scaled
-- linearly by how far along the map the ring is (Stage 1 -> MinBonusPercent,
-- Stage TotalStages -> MaxBonusPercent).
RingsConfig.MinBonusPercent = 0.05
RingsConfig.MaxBonusPercent = 0.08
RingsConfig.TotalStages = 26

return RingsConfig
