local AnimationsConfig = {
	ZombieIdle = "rbxassetid://114239750670806",
	ZombieWalk = "rbxassetid://102752811536327",

	FrontFlip = "rbxassetid://116253795995151"
}

-- Per-animation playback speed multipliers, passed as the `speed` argument to
-- AnimationController.Play/AnimationTrack:Play. Animations not listed here
-- just play at their default (1x) speed.
AnimationsConfig.PlaybackSpeeds = {
	FrontFlip = 2,
}

return AnimationsConfig
