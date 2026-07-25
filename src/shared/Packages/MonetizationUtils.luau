--//Services
local MarketplaceService = game:getService("MarketplaceService")

local MonetizationUtils = {}

function MonetizationUtils.GetProductPriceInRobux(productId: number) : number | nil
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
	end)
	if ok and info and info.PriceInRobux then
		return info.PriceInRobux
	end
end

return MonetizationUtils
