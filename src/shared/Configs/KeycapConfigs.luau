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

-- Landing-on-a-keycap "slam": deeper/snappier than a normal walk-over press.
Keycaps.LandSlamDepthMultiplier = 2.2
Keycaps.LandSlamDownTime = 0.08
Keycaps.LandSlamUpTime = 0.35

-- Ripple: nearby keycaps outward from the landed one, each a lighter slam,
-- staggered by distance so it reads as an outward wave.
Keycaps.RippleRadius = 6
Keycaps.RippleMaxDelay = 0.25
Keycaps.RippleDepthMultiplier = 0.6
Keycaps.RippleDownTime = 0.08
Keycaps.RippleUpTime = 0.3

-- Color infection: the keycaps directly landed on flash first (ring 0), then
-- each successive discrete ring of surrounding keycaps flashes in turn, like
-- an infection spreading outward from the landing spot.
Keycaps.InfectionColor = Color3.fromRGB(80, 220, 255)
Keycaps.InfectionMaxRings = 2
Keycaps.InfectionRingDelay = 0.12
Keycaps.InfectionFlashTime = 0.12
Keycaps.InfectionHoldTime = 0.15

return Keycaps