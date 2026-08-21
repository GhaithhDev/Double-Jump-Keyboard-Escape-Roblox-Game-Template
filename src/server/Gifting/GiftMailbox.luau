--[[
	GiftMailbox

	Durable delivery for gifts whose recipient isn't in this server when the
	Robux purchase completes. One record per recipient UserId in a dedicated
	DataStore (not the recipient's own profile - ProfileStore only allows the
	server currently holding that player's session lock to touch their data,
	and the recipient may not even be online anywhere). GiftingService drains
	this the moment the recipient's profile finishes loading, in whichever
	server they next join.

	Mirrors ItemShopService's atomic UpdateAsync pattern (read-transform-write
	in one call) so concurrent enqueues/drains from different servers can
	never clobber each other.
]]

local DataStoreService = game:GetService("DataStoreService")

local STORE = DataStoreService:GetDataStore("GiftMailbox")

export type GiftEntry = { Kind: string, Name: string }

local GiftMailbox = {}

function GiftMailbox.Enqueue(userId: number, kind: string, name: string)
	local ok, err = pcall(function()
		STORE:UpdateAsync(tostring(userId), function(old: { GiftEntry }?)
			local list = old or {}
			table.insert(list, { Kind = kind, Name = name })
			return list
		end)
	end)
	if not ok then
		warn(`GiftMailbox: failed to enqueue {kind} "{name}" for UserId {userId}:`, err)
	end
end

-- Atomically reads-and-clears; returns whatever was queued (possibly {}).
function GiftMailbox.DrainForPlayer(userId: number): { GiftEntry }
	local drained: { GiftEntry } = {}
	local ok, err = pcall(function()
		STORE:UpdateAsync(tostring(userId), function(old: { GiftEntry }?)
			drained = old or {}
			return {}
		end)
	end)
	if not ok then
		warn(`GiftMailbox: failed to drain mailbox for UserId {userId}:`, err)
		return {}
	end
	return drained
end

return GiftMailbox
