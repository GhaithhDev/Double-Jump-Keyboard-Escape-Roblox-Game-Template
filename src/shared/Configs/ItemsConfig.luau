local ItemsConfig = {}

ItemsConfig.RestockEvery = 5 * 60
ItemsConfig.ListingInStock = 4

-- Image = the item's picture, always rendered via ItemImageUtil with
-- ScaleType.Fit (never stretched) - no per-item aspect-ratio tuning needed,
-- so adding a new item is just one more entry here.
ItemsConfig.Items = {
    { Name = "Bone Bandana", Multiplier = .03, WinsPrice = 3000, Rarity = "Common", Image = "rbxassetid://115649693414966" },
    { Name = "Skull Pirate Hat", Multiplier = .05, WinsPrice = 25_000, Rarity = "UnCommon", Image = "rbxassetid://139593767660707" },
    { Name = "Ship in a Bottle", Multiplier = .1, WinsPrice = 250_000, Rarity = "Rare", Image = "rbxassetid://120615304127217" },
    { Name = "Skull Ice Cream", Multiplier = .15, WinsPrice = 3_500_000, Rarity = "Epic", Image = "rbxassetid://70591517203247" },
    { Name = "Golden Cutlass", Multiplier = .25, WinsPrice = 40_000_000, Rarity = "Legendary", Image = "rbxassetid://95206033483135" },
    { Name = "Pirate Parrot", Multiplier = .5, WinsPrice = 100_000_000, Rarity = "Mythic", Image = "rbxassetid://78165510841272" },
    { Name = "Treasure Chest", Multiplier = 1, WinsPrice = 1_000_000_000, Rarity = "Secret", Image = "rbxassetid://133439121140310" }
}

function ItemsConfig.GetItem(name: string)
    for _, item in ItemsConfig.Items do
        if item.Name == name then
            return item
        end
    end
    return nil
end

-- Items stack additively (unlike Trails/Auras' single-equip multiplier) -
-- each equipped unit adds its own Multiplier on top of the base 1x, so
-- equipping 2 copies of the same item counts its Multiplier twice.
function ItemsConfig.GetMultiplierForEquipped(equippedItems: { [string]: number }): number
    local total = 1
    for name, count in equippedItems do
        local item = ItemsConfig.GetItem(name)
        if item then
            total += count * item.Multiplier
        end
    end
    return total
end

return ItemsConfig