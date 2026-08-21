-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- PLACEHOLDER ProductIds (0) - replace with real Developer Product IDs from
-- the Creator Dashboard. MonetizationService.Start() warns loudly for any
-- entry still at 0.
return {
	GamePasses = {
		Treadmills = {
			Gold = 3612136116,
			Diamond = 3612136130,
			Zombie = 3612136118,
			Admin = 3612136100,
		},
		Trails = {
			Green = 3612135433,
			Blue = 3612135455,
			Purple = 3612135483,
			Red = 3612135508,
			Yellow = 3612135421
		},
		Auras = {
			Purple = 3612135589,
			Red = 3612135568,
			Yellow = 3612135543,
			Green = 3612135550,
			Blue = 3612135617
		},
		SpeedPass = {
        	Tier2 = 3612135885,
        	Tier4 = 3612135906,
        	Tier8 = 3612135923,
        	Tier16 = 3612135944,
    	},
    	WinsMultiplier = {
        	Double = 3612135813,
    	},
    	KeycapSounds = {
        	Unlock = 3612135688,
    	},
	},

	DevProducts = {
		RebirthSkip = 3612136033,
		Restock = 3709166608,
		UpgradeItemSlot = 3709166565,

		SkipToStage = {
			["2"] = 3612135554,
			["3"] = 3612135565, 
			["4"] = 3612135581,
			["5"] = 3612135595,
			["6"] = 3612135616,
			["7"] = 3612135653,
			["8"] = 3612135672,
			["9"] = 3612135687,
			["10"] = 3612135702,
			["11"] = 3612135714,
			["12"] = 3612135730,
			["13"] = 3612135741,
			["14"] = 3612135761,
			["15"] = 3612136724,
			["16"] = 3612124602,
			["17"] = 3612124632,
			["18"] = 3612124697,
			["19"] = 3612125486,
			["20"] = 3612125505,
			["21"] = 3612125525,
			["22"] = 3612125541,
			["23"] = 3612125636,
			["24"] = 3612125651,
			["25"] = 3612125674,
			["26"] = 3612125699,
		},

		ReviveToPreviousStage = 3612136069,

		XpBoost = {
			3612136058, -- 10 minutes
			3612136043, -- 30 minutes
			3612136031 -- 60 minutes
		},

		ServerBoost = {
        	3612135895, --2x
        	3612135872, --4x
        	3612135850, -- 6x
        	3612135825, --8x
        	3612135806, --10x
    	},

		-- Keyed by Rarity, not item name - every item of a rarity shares one
		Items = {
			Common = 3709170935,
			UnCommon = 3709170993,
			Rare = 3709171124,
			Epic = 3709171206,
			Legendary = 3709171320,
			Mythic = 3709171407,
			Secret = 3709171446,
		},
		GiftItems = {
			Common = 3709171497,
			UnCommon = 3709171533,
			Rare = 3709171574,
			Epic = 3709171631,
			Legendary = 3709171673,
			Mythic = 3709171705,
			Secret = 3709171753,
		},
		GiftTreadmills = {
			Gold = 3707895330,
			Diamond = 3707895379,
			Zombie = 3707895480,
			Admin = 3707895543,
		},
		PlusPercentXp = {
			FirstOption = 3612135728,
			SecondOption = 3612135742,
			ThirdOption = 3612135764
		},
		
		x2Win = 3612136988
	},
}
