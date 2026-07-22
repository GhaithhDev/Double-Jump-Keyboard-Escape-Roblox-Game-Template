local Keycaps = {}

Keycaps.KeycapBottomBaseSize = 2.1
Keycaps.OffsetBetweenKeycaps = .1
-- KeycapsPerYield: initial pass only, hidden behind the loading screen.
-- Runtime (render-distance) generation/destruction uses the smaller batch so
-- entering a big surface's range doesn't hitch a visible frame.
Keycaps.KeycapsPerYield = 150
Keycaps.KeycapsPerYieldRuntime = 40
Keycaps.ClientPressCheckRate = 0.05
Keycaps.PressHitboxSize = Vector3.new(4,6,4)
Keycaps.ReleaseKeyDistance = 7
Keycaps.PressDepth = 1
Keycaps.PressDownTime = 0.1
Keycaps.PressUpTime = 0.3
Keycaps.ClickSoundCooldown = 0.08
Keycaps.ServerTickRate = .05

Keycaps.RenderDistanceEnabled = false
Keycaps.KeycapRenderDistance = 150
Keycaps.KeycapUnloadDistance = 280
Keycaps.RenderRate = .2

return Keycaps 