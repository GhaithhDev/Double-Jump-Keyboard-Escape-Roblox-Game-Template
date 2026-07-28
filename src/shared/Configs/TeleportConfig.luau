export type StageEntry = {
	TeleportTo: number,
	UIcolor: Color3,
}

-- Each entry drives one auto-generated frame in the Teleport Stage menu (see
-- TeleportController.Start, which clones StageTemplateFrame once per entry).
--
-- TeleportTo: destination stage number - must have at least 2 Tags.WIN_PART
--   parts in the world with a matching Stage attribute (see
--   TeleportService.GetTeleportPositionFromStageNum), and ideally a
--   MonetizationConfig.DevProducts.SkipToStage entry (for the Robux skip -
--   without one the Robux button just tells the player it's unavailable yet).
-- UIcolor: background tint applied to the generated frame.
--
-- Wins price for the free/grind path is intentionally NOT stored here - it's
-- read live from WinsConfig.GetWinsForStage(stageNumber) (by both
-- TeleportService and TeleportController) so a stage's teleport cost always
-- matches its own win-part payout, with a single source of truth.
local Stages = {
	{ TeleportTo = 2, UIcolor = Color3.fromRGB(60, 245, 255) },
	{ TeleportTo = 3, UIcolor = Color3.fromRGB(60, 255, 140) },
	{ TeleportTo = 4, UIcolor = Color3.fromRGB(100, 255, 80) },
	{ TeleportTo = 5, UIcolor = Color3.fromRGB(200, 255, 60) },
	{ TeleportTo = 6, UIcolor = Color3.fromRGB(255, 200, 60) },
	{ TeleportTo = 7, UIcolor = Color3.fromRGB(255, 140, 60) },
	{ TeleportTo = 8, UIcolor = Color3.fromRGB(255, 80, 120) },
	{ TeleportTo = 9, UIcolor = Color3.fromRGB(121, 22, 102) },
	{ TeleportTo = 10, UIcolor = Color3.fromRGB(60, 5, 34) },
	{ TeleportTo = 11, UIcolor = Color3.fromRGB(60, 53, 26) },
	{ TeleportTo = 12, UIcolor = Color3.fromRGB(148, 125, 34) },
	{ TeleportTo = 13, UIcolor = Color3.fromRGB(192, 158, 22) },
	{ TeleportTo = 14, UIcolor = Color3.fromRGB(255, 204, 0) },
	{ TeleportTo = 15, UIcolor = Color3.fromRGB(180, 20, 20) },
	{ TeleportTo = 16, UIcolor = Color3.fromRGB(255, 69, 0) },
	{ TeleportTo = 17, UIcolor = Color3.fromRGB(10, 10, 60) },
	{ TeleportTo = 18, UIcolor = Color3.fromRGB(139, 0, 0) },
	{ TeleportTo = 19, UIcolor = Color3.fromRGB(102, 0, 204) },
	{ TeleportTo = 20, UIcolor = Color3.fromRGB(85, 107, 47) },
	{ TeleportTo = 21, UIcolor = Color3.fromRGB(148, 0, 211) },
	{ TeleportTo = 22, UIcolor = Color3.fromRGB(75, 0, 130) },
	{ TeleportTo = 23, UIcolor = Color3.fromRGB(25, 25, 112) },
	{ TeleportTo = 24, UIcolor = Color3.fromRGB(0, 206, 209) },
	{ TeleportTo = 25, UIcolor = Color3.fromRGB(255, 223, 186) },
	{ TeleportTo = 26, UIcolor = Color3.fromRGB(255, 255, 255) },
}

-- Fixed, hand-placed positions to teleport a player back to (e.g. after a Win)
-- without relying on streamed-in Workspace parts like PlayerSpawners, which
-- aren't guaranteed to have streamed in yet under StreamingEnabled. Keyed by
-- world number - only World 1 exists so far.
local WorldTeleportPositions = {
	[1] = Vector3.new(0.555, 6.84, 94.665),
}

return {
	Stages = Stages,
	WorldTeleportPositions = WorldTeleportPositions,
}
