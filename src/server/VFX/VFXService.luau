local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)

local VFXService = {}

-- Cosmetic-only relay, same "server-authored, client-rendered" treatment as
-- AnimationService: the client that jumped can't spawn VFX visible to other
-- clients on its own, so it asks the server to broadcast the request to
-- everyone (including itself).
local function onRequestPlayJumpVfx(player: Player,lifeTime)
	local character = player.Character
	if not character then return end

	Net:RemoteEvent("PlayJumpVfx"):FireAllClients(character,lifeTime)
end

local function onRequestPlayLandVfx(player: Player, lifeTime)
	local character = player.Character
	if not character then return end

	Net:RemoteEvent("PlayLandVfx"):FireAllClients(character, lifeTime)
end

function VFXService.Start()
	Net:Connect("RequestPlayJumpVfx", onRequestPlayJumpVfx)
	Net:Connect("RequestPlayLandVfx", onRequestPlayLandVfx)
end

return VFXService
