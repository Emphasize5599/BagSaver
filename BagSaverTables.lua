--[[

	Hand-coded data tables for use in BagSaver

--]]


-- Globals
BagSaverTables = {}

local IC = BagSaverCompat.ItemClass
local WS = BagSaverCompat.WeaponSubclass
local AS = BagSaverCompat.ArmorSubclass

-- Useful snippet to get the ids and names for all subtypes
--for _, subClassID in pairs(C_AuctionHouse.GetAuctionItemSubClasses(Enum.ItemClass.Weapon)) do
--    print(subClassID, (GetItemSubClassInfo(Enum.ItemClass.Weapon, subClassID)))
--end

function BagSaverTables.ItemIsWeapon(item)
	if item.classID == IC.Weapon then
		if item.subClassID == WS.Fishingpole or item.subClassID == WS.Generic or item.subClassID == WS.Obsolete3 then
			return false
		else
			return true
		end
	end
	return false
end

function BagSaverTables.ItemIsArmor(item)
	if item.classID == IC.Armor then
		return true
	end
	return false
end

function BagSaverTables.ItemIsRangedWeapon(item)
	if BagSaverTables.ItemIsWeapon(item) then
		if item.subClassID == WS.Bows or
			item.subClassID == WS.Crossbow or
			item.subClassID == WS.Guns or
			item.subClassID == WS.Thrown then
			--print(item.name .. " is ranged weapon " .. item.classID .. " " .. item.subClassID)
			return true
		end
	end
	--print(item.name .. "is not ranged " .. item.classID .. " " .. item.subClassID)
	return false
end

-- Melee weapon types (used for MoP Hunters, who get nothing from melee weapons)
local MeleeSubclasses = {
	[WS.Axe1H] = true, [WS.Axe2H] = true, [WS.Mace1H] = true, [WS.Mace2H] = true,
	[WS.Polearm] = true, [WS.Sword1H] = true, [WS.Sword2H] = true, [WS.Warglaive] = true,
	[WS.Staff] = true, [WS.Unarmed] = true, [WS.Dagger] = true,
}
function BagSaverTables.ItemIsMeleeWeapon(item)
	return item.classID == IC.Weapon and MeleeSubclasses[item.subClassID] == true
end

-- In MoP, Hunters/Shamans wear leather and Warriors/Paladins wear mail until level 40
local ArmorBelow40 = {
	HUNTER = AS.Leather, SHAMAN = AS.Leather,
	WARRIOR = AS.Mail, PALADIN = AS.Mail,
}
function BagSaverTables.IsNonPrimaryArmor(playerClass, subClassID)
	local classTable = BagSaverTables["NonPrimaryArmor"][playerClass]
	if not classTable or classTable[subClassID] == nil then
		return false
	end
	if UnitLevel("player") < 40 and ArmorBelow40[playerClass] == subClassID then
		return false
	end
	return true
end

-- Functions for data tables
function BagSaverTables.DumpEquipmentTable()
	for className, localizedClassName in pairs(LOCALIZED_CLASS_NAMES_MALE) do
		print(className)
		for itemClassID,v in pairs(BagSaverTables["UnusableEquipment"][className]) do
			print(" " .. tostring(BagSaverCompat.GetItemClassInfo(itemClassID)))
			for itemSubClassID,v in pairs(BagSaverTables["UnusableEquipment"][className][itemClassID]) do
				print("  " .. tostring(BagSaverCompat.GetItemSubClassInfo(itemClassID, itemSubClassID)),v)
			end
		end
	end
end

function BagSaverTables.DumpNonPrimaryArmorTable()
	for className, localizedClassName in pairs(LOCALIZED_CLASS_NAMES_MALE) do
		print(className)
		print(" Always:")
		for armorSubClassID,v in pairs(BagSaverTables["NonPrimaryArmor"][className]) do
			print("  " .. tostring(BagSaverCompat.GetItemSubClassInfo(IC.Armor, armorSubClassID)))
		end
	end
end

function BagSaverTables.DumpCraftingToolsTable()
	for id, name in pairs(BagSaverTables["CraftingTools"]) do
		print(id, name)
	end
end

function BagSaverTables.DumpFishingToolsTable()
	for id, name in pairs(BagSaverTables["FishingTools"]) do
		print(id, name)
	end
end

function BagSaverTables.DumpMiscTable()
	for id, name in pairs(BagSaverTables["Miscellaneous"]) do
		print(id, name)
	end
end

-- Table definitions

--UnusuableEquipment - Lists what gear is unusable for each class
local UnusableEquipment = {}
BagSaverTables["UnusableEquipment"] = UnusableEquipment

--Initialize our table structure for each class
--UnusableEquipment["CLASS"] = {}
--UnusableEquipment["CLASS"][Enum.ItemClass.Weapon] = {}
--UnusableEquipment["CLASS"][Enum.ItemClass.Armor] = {}
for _, className in ipairs(BagSaverCompat.ClassTokens) do
	UnusableEquipment[className] = {}
	UnusableEquipment[className][IC.Weapon] = {}
	UnusableEquipment[className][IC.Armor] = {}
end

--Reference for all equipment and armor types
--[[
UnusableEquipment["CLASS"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Dagger] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Axe1H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Mace1H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Sword1H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Staff] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["CLASS"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["CLASS"][IC.Armor][AS.Cloth] = 1
UnusableEquipment["CLASS"][IC.Armor][AS.Leather] = 1
UnusableEquipment["CLASS"][IC.Armor][AS.Mail] = 1
UnusableEquipment["CLASS"][IC.Armor][AS.Plate] = 1
UnusableEquipment["CLASS"][IC.Armor][AS.Shield] = 1
--]]

UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Dagger] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Staff] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["DEATHKNIGHT"][IC.Armor][AS.Shield] = 1

UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Staff] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["DEMONHUNTER"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["DEMONHUNTER"][IC.Armor][AS.Mail] = 1
UnusableEquipment["DEMONHUNTER"][IC.Armor][AS.Plate] = 1
UnusableEquipment["DEMONHUNTER"][IC.Armor][AS.Shield] = 1

UnusableEquipment["DRUID"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Axe1H] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Sword1H] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["DRUID"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["DRUID"][IC.Armor][AS.Mail] = 1
UnusableEquipment["DRUID"][IC.Armor][AS.Plate] = 1
UnusableEquipment["DRUID"][IC.Armor][AS.Shield] = 1

UnusableEquipment["EVOKER"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["EVOKER"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["EVOKER"][IC.Armor][AS.Plate] = 1
UnusableEquipment["EVOKER"][IC.Armor][AS.Shield] = 1

UnusableEquipment["HUNTER"][IC.Weapon][WS.Mace1H] = 1
UnusableEquipment["HUNTER"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["HUNTER"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["HUNTER"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["HUNTER"][IC.Armor][AS.Plate] = 1
UnusableEquipment["HUNTER"][IC.Armor][AS.Shield] = 1

UnusableEquipment["MAGE"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Axe1H] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Mace1H] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["MAGE"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["MAGE"][IC.Armor][AS.Leather] = 1
UnusableEquipment["MAGE"][IC.Armor][AS.Mail] = 1
UnusableEquipment["MAGE"][IC.Armor][AS.Plate] = 1
UnusableEquipment["MAGE"][IC.Armor][AS.Shield] = 1

UnusableEquipment["MONK"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Dagger] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["MONK"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["MONK"][IC.Armor][AS.Mail] = 1
UnusableEquipment["MONK"][IC.Armor][AS.Plate] = 1
UnusableEquipment["MONK"][IC.Armor][AS.Shield] = 1

UnusableEquipment["PALADIN"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Dagger] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Staff] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["PALADIN"][IC.Weapon][WS.Warglaive] = 1

UnusableEquipment["PRIEST"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Axe1H] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Sword1H] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["PRIEST"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["PRIEST"][IC.Armor][AS.Leather] = 1
UnusableEquipment["PRIEST"][IC.Armor][AS.Mail] = 1
UnusableEquipment["PRIEST"][IC.Armor][AS.Plate] = 1
UnusableEquipment["PRIEST"][IC.Armor][AS.Shield] = 1

UnusableEquipment["ROGUE"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Staff] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["ROGUE"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["ROGUE"][IC.Armor][AS.Mail] = 1
UnusableEquipment["ROGUE"][IC.Armor][AS.Plate] = 1
UnusableEquipment["ROGUE"][IC.Armor][AS.Shield] = 1

UnusableEquipment["SHAMAN"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Sword1H] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["SHAMAN"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["SHAMAN"][IC.Armor][AS.Plate] = 1

UnusableEquipment["WARLOCK"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Unarmed] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Axe1H] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Mace1H] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Polearm] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Axe2H] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Mace2H] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Sword2H] = 1
UnusableEquipment["WARLOCK"][IC.Weapon][WS.Warglaive] = 1
UnusableEquipment["WARLOCK"][IC.Armor][AS.Leather] = 1
UnusableEquipment["WARLOCK"][IC.Armor][AS.Mail] = 1
UnusableEquipment["WARLOCK"][IC.Armor][AS.Plate] = 1
UnusableEquipment["WARLOCK"][IC.Armor][AS.Shield] = 1

UnusableEquipment["WARRIOR"][IC.Weapon][WS.Bows] = 1
UnusableEquipment["WARRIOR"][IC.Weapon][WS.Crossbow] = 1
UnusableEquipment["WARRIOR"][IC.Weapon][WS.Guns] = 1
UnusableEquipment["WARRIOR"][IC.Weapon][WS.Thrown] = 1
UnusableEquipment["WARRIOR"][IC.Weapon][WS.Wand] = 1
UnusableEquipment["WARRIOR"][IC.Weapon][WS.Warglaive] = 1

--[[
	WoW Forever uses Classic Era weapon proficiencies, which differ from MoP:
	Hunters use melee weapons, Warriors/Rogues can use bows/guns/crossbows,
	Rogues can't use axes, Druids can't use polearms, etc. Forever's new
	race/class combos (Dwarf Shaman, Undead Paladin...) don't change these.
	Only "could never equip" counts; talent-learned types (Shaman 2H axes/maces)
	stay usable.
--]]
if BagSaverCompat.IsForever then
	local ForeverUnusable = {
		WARRIOR = { weapons = { WS.Wand } },
		PALADIN = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Dagger, WS.Unarmed, WS.Staff, WS.Wand } },
		HUNTER  = { weapons = { WS.Mace1H, WS.Mace2H, WS.Wand }, armor = { AS.Plate, AS.Shield } },
		ROGUE   = { weapons = { WS.Axe1H, WS.Axe2H, WS.Polearm, WS.Staff, WS.Mace2H, WS.Sword2H, WS.Wand },
		            armor = { AS.Mail, AS.Plate, AS.Shield } },
		PRIEST  = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Axe1H, WS.Axe2H, WS.Sword1H,
		                        WS.Sword2H, WS.Mace2H, WS.Polearm, WS.Unarmed },
		            armor = { AS.Leather, AS.Mail, AS.Plate, AS.Shield } },
		MAGE    = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Axe1H, WS.Axe2H, WS.Mace1H,
		                        WS.Mace2H, WS.Sword2H, WS.Polearm, WS.Unarmed },
		            armor = { AS.Leather, AS.Mail, AS.Plate, AS.Shield } },
		WARLOCK = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Axe1H, WS.Axe2H, WS.Mace1H,
		                        WS.Mace2H, WS.Sword2H, WS.Polearm, WS.Unarmed },
		            armor = { AS.Leather, AS.Mail, AS.Plate, AS.Shield } },
		DRUID   = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Axe1H, WS.Axe2H, WS.Sword1H,
		                        WS.Sword2H, WS.Polearm, WS.Wand },
		            armor = { AS.Mail, AS.Plate, AS.Shield } },
		SHAMAN  = { weapons = { WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown, WS.Sword1H, WS.Sword2H, WS.Polearm, WS.Wand },
		            armor = { AS.Plate } },
	}
	for className, rules in pairs(ForeverUnusable) do
		local t = UnusableEquipment[className]
		t[IC.Weapon] = {}
		t[IC.Armor] = {}
		for _, sub in ipairs(rules.weapons or {}) do t[IC.Weapon][sub] = 1 end
		for _, sub in ipairs(rules.armor or {}) do t[IC.Armor][sub] = 1 end
	end
end

-- Items BagSaver must never sell or trash, whatever any rule or junk plugin says:
-- ammo, quivers/ammo pouches/soul bags, soul shards, and health/mana sources
-- (option keepHealthMana).
local ProtectedItems = {
	[6265] = "Soul Shard",
}
-- Reagents a class's own spells use up (bought from a reagent vendor).
local ClassReagents = {
	PALADIN = { [17033] = "Symbol of Divinity", [21177] = "Symbol of Kings" },
}
function BagSaverTables.IsClassReagent(item)
	local list = ClassReagents[select(2, UnitClass("player")) or ""]
	return list ~= nil and list[item.id] ~= nil
end
function BagSaverTables.ItemIsProtected(item)
	if BagSaverTables.IsClassReagent(item) then
		return true
	end
	if item.classID == IC.Projectile or item.classID == IC.Quiver then
		return true
	end
	if ProtectedItems[item.id] ~= nil then
		return true
	end
	-- Food, drink, potions, bandages and anything else that restores health or mana
	if BagSaver and BagSaver.IsHealthOrManaSource and BagSaver.IsHealthOrManaSource(item) then
		return true
	end
	-- All food and potions, and what your pet eats (options keepFood, keepPotions, keepPetFood)
	if BagSaver and BagSaver.IsKeptFoodOrPotion and BagSaver.IsKeptFoodOrPotion(item) then
		return true
	end
	-- Recipes and reagents for professions you know (options keepRecipes, keepReagents)
	if BagSaver and BagSaver.ProfessionProtected and BagSaver.ProfessionProtected(item) then
		return true
	end
	-- Items a quest in your log still needs (Linen Cloth for a turn-in, meat for a cooking quest...)
	return BagSaver and BagSaver.ItemIsNeededForQuest and BagSaver.ItemIsNeededForQuest(item) or false
end

--NonPrimaryArmor - Lists what armor types are non-primary for each class
local NonPrimaryArmor = {}
BagSaverTables["NonPrimaryArmor"] = NonPrimaryArmor

--Initialize our table structure
--NonPrimaryArmor["CLASS"] = {}
for _, className in ipairs(BagSaverCompat.ClassTokens) do
	NonPrimaryArmor[className] = {}
end
NonPrimaryArmor["DEATHKNIGHT"][AS.Cloth] = 1
NonPrimaryArmor["DEATHKNIGHT"][AS.Leather] = 1
NonPrimaryArmor["DEATHKNIGHT"][AS.Mail] = 1

NonPrimaryArmor["DEMONHUNTER"][AS.Cloth] = 1

NonPrimaryArmor["DRUID"][AS.Cloth] = 1

NonPrimaryArmor["EVOKER"][AS.Cloth] = 1
NonPrimaryArmor["EVOKER"][AS.Leather] = 1

NonPrimaryArmor["HUNTER"][AS.Cloth] = 1
NonPrimaryArmor["HUNTER"][AS.Leather] = 1

NonPrimaryArmor["MONK"][AS.Cloth] = 1

NonPrimaryArmor["PALADIN"][AS.Cloth] = 1
NonPrimaryArmor["PALADIN"][AS.Leather] = 1
NonPrimaryArmor["PALADIN"][AS.Mail] = 1

NonPrimaryArmor["ROGUE"][AS.Cloth] = 1

NonPrimaryArmor["SHAMAN"][AS.Cloth] = 1
NonPrimaryArmor["SHAMAN"][AS.Leather] = 1

NonPrimaryArmor["WARRIOR"][AS.Cloth] = 1
NonPrimaryArmor["WARRIOR"][AS.Leather] = 1
NonPrimaryArmor["WARRIOR"][AS.Mail] = 1

--List of tools used in tradeskills
local CraftingTools = {}
BagSaverTables["CraftingTools"] = CraftingTools
CraftingTools[6219] = "Arclight Spanner"
CraftingTools[5956] = "Blacksmith Hammer"
CraftingTools[40893] = "Bladed Pickaxe"
CraftingTools[40772] = "Gnomish Army Knife"
CraftingTools[10498] = "Gyromatic Micro-Adjuster"
CraftingTools[40892] = "Hammer Pick"
CraftingTools[2901] = "Mining Pick"
CraftingTools[22462] = "Runed Adamantite Rod"
CraftingTools[16207] = "Runed Arcanite Rod"
CraftingTools[6218] = "Runed Copper Rod"
CraftingTools[22463] = "Runed Eternium Rod"
CraftingTools[22461] = "Runed Fel Iron Rod"
CraftingTools[11130] = "Runed Golden Rod"
CraftingTools[6339] = "Runed Silver Rod"
CraftingTools[44452] = "Runed Titanium Rod"
CraftingTools[11145] = "Runed Truesilver Rod"
CraftingTools[7005] = "Skinning Knife"
CraftingTools[39505] = "Virtuoso Inking Set"
CraftingTools[116913] = "Peon's Mining Pick"

local FishingTools = {}
BagSaverTables["FishingTools"] = FishingTools
FishingTools[6811] = "Aquadynamic Fish Lens"
FishingTools[6530] = "Nightcrawlers"
FishingTools[6533] = "Aquadynamic Fish Attractor"
FishingTools[6532] = "Bright Baubles"
FishingTools[7307] = "Flesh Eating Worm"
FishingTools[33820] = "Weather-Beaten Fishing Hat"
FishingTools[34861] = "Sharpened Fish Hook"
FishingTools[46006] = "Glow Worm"

local Miscellaneous = {}
BagSaverTables["Miscellaneous"] = Miscellaneous
Miscellaneous[50741] = "Vile Fumigator's Mask"
Miscellaneous[116913] = "Peon's Mining Pick"
Miscellaneous[116916] = "Gorepetal's Gentle Grasp"

-- Crafting reagents and the professions whose recipes use them (Classic
-- recipes, 740 items). BagSaver keeps an "Either" item that's a reagent for a
-- profession you know. Generated from the wow-classic-items database.
BagSaverTables.ProfessionReagents = {
	[118] = "Alchemy",
	[159] = "Cooking,Engineering",
	[723] = "Cooking",
	[729] = "Cooking",
	[730] = "Cooking",
	[731] = "Cooking",
	[765] = "Alchemy",
	[769] = "Cooking",
	[774] = "Blacksmithing,Engineering,Jewelcrafting",
	[783] = "Leatherworking",
	[785] = "Alchemy,Cooking,Inscription",
	[814] = "Engineering",
	[818] = "Blacksmithing,Engineering,Jewelcrafting",
	[929] = "Tailoring",
	[1015] = "Cooking",
	[1080] = "Cooking",
	[1081] = "Cooking",
	[1179] = "Cooking",
	[1206] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking",
	[1210] = "Blacksmithing,Engineering,Jewelcrafting",
	[1288] = "Alchemy,First Aid",
	[1468] = "Cooking",
	[1475] = "First Aid",
	[1529] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[1705] = "Blacksmithing,Engineering,Jewelcrafting",
	[2251] = "Cooking",
	[2318] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[2319] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[2320] = "Leatherworking,Tailoring",
	[2321] = "Blacksmithing,Leatherworking,Tailoring",
	[2324] = "Leatherworking,Tailoring",
	[2325] = "Leatherworking,Tailoring",
	[2447] = "Alchemy",
	[2449] = "Alchemy",
	[2450] = "Alchemy",
	[2452] = "Alchemy,Cooking",
	[2453] = "Alchemy",
	[2457] = "Leatherworking",
	[2459] = "Blacksmithing,Leatherworking",
	[2589] = "Blacksmithing,Engineering,First Aid,Tailoring",
	[2592] = "Blacksmithing,Engineering,First Aid,Tailoring",
	[2593] = "Cooking",
	[2594] = "Cooking",
	[2596] = "Cooking",
	[2604] = "Leatherworking,Tailoring",
	[2605] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[2672] = "Cooking",
	[2673] = "Cooking",
	[2674] = "Cooking",
	[2675] = "Cooking",
	[2677] = "Cooking",
	[2678] = "Cooking",
	[2770] = "Mining",
	[2771] = "Mining",
	[2772] = "Mining",
	[2775] = "Mining",
	[2776] = "Mining",
	[2835] = "Blacksmithing,Engineering,Jewelcrafting",
	[2836] = "Blacksmithing,Engineering,Jewelcrafting",
	[2838] = "Blacksmithing,Engineering,Jewelcrafting",
	[2840] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Mining",
	[2841] = "Blacksmithing,Engineering,Jewelcrafting",
	[2842] = "Blacksmithing,Engineering,Jewelcrafting",
	[2880] = "Blacksmithing,Engineering",
	[2886] = "Cooking",
	[2901] = "Engineering",
	[2924] = "Cooking",
	[2934] = "Leatherworking",
	[2996] = "Tailoring",
	[2997] = "Leatherworking,Tailoring",
	[3164] = "Alchemy",
	[3172] = "Cooking",
	[3173] = "Cooking",
	[3174] = "Cooking",
	[3182] = "Leatherworking,Tailoring",
	[3355] = "Alchemy",
	[3356] = "Alchemy,Leatherworking",
	[3357] = "Alchemy",
	[3358] = "Alchemy",
	[3369] = "Alchemy",
	[3371] = "Alchemy,Enchanting",
	[3372] = "Alchemy,Enchanting",
	[3383] = "Leatherworking,Tailoring",
	[3389] = "Leatherworking",
	[3390] = "Leatherworking",
	[3391] = "Blacksmithing,Jewelcrafting",
	[3404] = "Cooking",
	[3466] = "Blacksmithing",
	[3470] = "Blacksmithing",
	[3478] = "Blacksmithing",
	[3486] = "Blacksmithing",
	[3575] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Mining",
	[3576] = "Mining",
	[3577] = "Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[3667] = "Cooking",
	[3685] = "Cooking",
	[3712] = "Cooking",
	[3730] = "Cooking",
	[3731] = "Cooking",
	[3818] = "Alchemy",
	[3819] = "Alchemy",
	[3820] = "Alchemy",
	[3821] = "Alchemy,Cooking",
	[3823] = "Blacksmithing",
	[3824] = "Alchemy,Blacksmithing,Jewelcrafting,Leatherworking,Tailoring",
	[3827] = "Jewelcrafting,Tailoring",
	[3829] = "Blacksmithing,Engineering,Tailoring",
	[3857] = "Mining",
	[3858] = "Alchemy,Mining",
	[3859] = "Blacksmithing,Engineering",
	[3860] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting",
	[3864] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[4096] = "Leatherworking",
	[4231] = "Leatherworking",
	[4232] = "Leatherworking",
	[4233] = "Leatherworking",
	[4234] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[4235] = "Leatherworking",
	[4236] = "Leatherworking",
	[4243] = "Leatherworking",
	[4246] = "Leatherworking",
	[4255] = "Blacksmithing",
	[4289] = "Leatherworking",
	[4291] = "Leatherworking,Tailoring",
	[4304] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[4305] = "Leatherworking,Tailoring",
	[4306] = "Blacksmithing,Engineering,First Aid,Tailoring",
	[4337] = "Engineering,Leatherworking,Tailoring",
	[4338] = "Blacksmithing,Engineering,First Aid,Leatherworking,Tailoring",
	[4339] = "Engineering,Tailoring",
	[4340] = "Leatherworking,Tailoring",
	[4341] = "Tailoring",
	[4342] = "Alchemy,Engineering,Leatherworking,Tailoring",
	[4357] = "Engineering",
	[4359] = "Engineering",
	[4361] = "Engineering",
	[4363] = "Engineering",
	[4364] = "Engineering",
	[4368] = "Engineering",
	[4371] = "Engineering",
	[4375] = "Engineering",
	[4377] = "Engineering",
	[4382] = "Engineering",
	[4385] = "Engineering",
	[4387] = "Engineering",
	[4389] = "Engineering",
	[4394] = "Engineering",
	[4399] = "Engineering",
	[4400] = "Engineering",
	[4402] = "Alchemy,Cooking,Engineering",
	[4404] = "Engineering",
	[4407] = "Engineering",
	[4461] = "Leatherworking",
	[4470] = "Enchanting,Engineering",
	[4589] = "Tailoring",
	[4603] = "Cooking",
	[4611] = "Engineering",
	[4625] = "Alchemy,Enchanting,Tailoring",
	[4655] = "Cooking",
	[5051] = "Cooking",
	[5082] = "Leatherworking",
	[5373] = "Leatherworking",
	[5465] = "Cooking",
	[5466] = "Cooking",
	[5467] = "Cooking",
	[5468] = "Cooking",
	[5469] = "Cooking",
	[5470] = "Cooking",
	[5471] = "Cooking",
	[5498] = "Blacksmithing,Jewelcrafting,Leatherworking,Tailoring",
	[5500] = "Blacksmithing,Enchanting,Leatherworking,Tailoring",
	[5503] = "Cooking",
	[5504] = "Cooking",
	[5633] = "Leatherworking",
	[5635] = "Alchemy,Blacksmithing",
	[5637] = "Alchemy,Blacksmithing,Jewelcrafting,Leatherworking",
	[5784] = "Leatherworking",
	[5785] = "Leatherworking",
	[5956] = "Engineering",
	[5966] = "Blacksmithing",
	[6037] = "Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[6048] = "Tailoring",
	[6149] = "Jewelcrafting",
	[6217] = "Enchanting",
	[6218] = "Enchanting",
	[6260] = "Tailoring",
	[6261] = "Tailoring",
	[6289] = "Cooking",
	[6291] = "Cooking",
	[6303] = "Cooking",
	[6308] = "Cooking",
	[6317] = "Cooking",
	[6338] = "Enchanting",
	[6339] = "Enchanting",
	[6358] = "Alchemy",
	[6359] = "Alchemy",
	[6361] = "Cooking",
	[6362] = "Cooking",
	[6370] = "Alchemy",
	[6371] = "Alchemy,Tailoring",
	[6470] = "Leatherworking",
	[6471] = "Leatherworking",
	[6522] = "Alchemy,Cooking",
	[6530] = "Engineering",
	[6889] = "Cooking",
	[7005] = "Engineering",
	[7067] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7068] = "Alchemy,Blacksmithing,Engineering,Tailoring",
	[7069] = "Blacksmithing,Engineering,Tailoring",
	[7070] = "Alchemy,Blacksmithing,Jewelcrafting,Leatherworking,Tailoring",
	[7071] = "Leatherworking,Tailoring",
	[7072] = "Tailoring",
	[7075] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking",
	[7076] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7077] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7078] = "Alchemy,Blacksmithing,Enchanting,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7079] = "Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7080] = "Alchemy,Blacksmithing,Engineering,Leatherworking,Tailoring",
	[7081] = "Blacksmithing,Jewelcrafting,Leatherworking",
	[7082] = "Alchemy,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[7191] = "Engineering",
	[7286] = "Leatherworking",
	[7287] = "Leatherworking",
	[7387] = "Engineering",
	[7392] = "Leatherworking",
	[7909] = "Blacksmithing,Engineering,Jewelcrafting",
	[7910] = "Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[7911] = "Mining",
	[7912] = "Blacksmithing,Engineering,Jewelcrafting",
	[7966] = "Blacksmithing",
	[7971] = "Blacksmithing,Enchanting,Jewelcrafting,Leatherworking,Tailoring",
	[7972] = "Alchemy,Blacksmithing,Engineering,Tailoring",
	[7974] = "Cooking",
	[8150] = "Cooking,Engineering,Leatherworking",
	[8151] = "Engineering,Jewelcrafting,Leatherworking",
	[8152] = "Jewelcrafting,Leatherworking",
	[8153] = "Alchemy,Blacksmithing,Engineering,Leatherworking,Tailoring",
	[8154] = "Leatherworking",
	[8165] = "Leatherworking",
	[8167] = "Leatherworking",
	[8169] = "Leatherworking",
	[8170] = "Blacksmithing,Enchanting,Engineering,Leatherworking,Tailoring",
	[8171] = "Leatherworking",
	[8172] = "Leatherworking",
	[8343] = "Leatherworking,Tailoring",
	[8365] = "Cooking",
	[8831] = "Alchemy,Enchanting,Tailoring",
	[8836] = "Alchemy",
	[8838] = "Alchemy",
	[8839] = "Alchemy",
	[8845] = "Alchemy",
	[8846] = "Alchemy",
	[8925] = "Alchemy,Enchanting",
	[8949] = "Leatherworking",
	[8951] = "Leatherworking",
	[9060] = "Engineering",
	[9061] = "Cooking,Engineering",
	[9149] = "Alchemy",
	[9210] = "Tailoring",
	[9260] = "Alchemy",
	[9262] = "Alchemy",
	[10026] = "Engineering",
	[10285] = "Engineering,Leatherworking,Tailoring",
	[10286] = "Alchemy,Engineering,Jewelcrafting,Tailoring",
	[10290] = "Tailoring",
	[10500] = "Engineering",
	[10502] = "Engineering",
	[10505] = "Engineering",
	[10507] = "Engineering",
	[10543] = "Engineering",
	[10546] = "Engineering",
	[10558] = "Engineering",
	[10559] = "Engineering",
	[10560] = "Engineering",
	[10561] = "Engineering",
	[10576] = "Engineering",
	[10577] = "Engineering",
	[10586] = "Engineering",
	[10592] = "Engineering",
	[10620] = "Alchemy,Mining",
	[10647] = "Engineering",
	[10648] = "Engineering,Inscription",
	[10938] = "Enchanting",
	[10939] = "Enchanting",
	[10940] = "Enchanting",
	[11040] = "Tailoring",
	[11082] = "Enchanting",
	[11083] = "Enchanting,Jewelcrafting",
	[11128] = "Enchanting",
	[11130] = "Enchanting",
	[11134] = "Enchanting",
	[11135] = "Enchanting",
	[11137] = "Enchanting,Jewelcrafting,Tailoring",
	[11144] = "Enchanting",
	[11145] = "Enchanting",
	[11176] = "Alchemy,Enchanting,Mining,Tailoring",
	[11178] = "Jewelcrafting",
	[11291] = "Enchanting,Engineering",
	[11370] = "Mining",
	[11371] = "Blacksmithing,Engineering,Jewelcrafting",
	[11382] = "Blacksmithing,Jewelcrafting",
	[11754] = "Blacksmithing,Jewelcrafting,Leatherworking",
	[12037] = "Cooking",
	[12184] = "Cooking",
	[12202] = "Cooking",
	[12203] = "Cooking",
	[12204] = "Cooking",
	[12205] = "Cooking",
	[12206] = "Cooking",
	[12207] = "Cooking",
	[12208] = "Cooking",
	[12223] = "Cooking",
	[12359] = "Alchemy,Blacksmithing,Enchanting,Engineering,Jewelcrafting,Mining",
	[12360] = "Blacksmithing,Engineering,Jewelcrafting,Mining,Tailoring",
	[12361] = "Blacksmithing,Engineering,Jewelcrafting",
	[12363] = "Alchemy,Jewelcrafting",
	[12364] = "Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[12365] = "Blacksmithing,Engineering,Jewelcrafting",
	[12607] = "Leatherworking",
	[12644] = "Blacksmithing",
	[12655] = "Blacksmithing",
	[12662] = "Blacksmithing,Jewelcrafting,Tailoring",
	[12753] = "Blacksmithing,Leatherworking",
	[12799] = "Blacksmithing,Engineering,Jewelcrafting",
	[12800] = "Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[12803] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[12804] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[12808] = "Alchemy,Blacksmithing,Cooking,Engineering,Jewelcrafting,Tailoring",
	[12809] = "Blacksmithing,Leatherworking,Tailoring",
	[12810] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[12811] = "Blacksmithing,Tailoring",
	[12938] = "Alchemy,Jewelcrafting",
	[13422] = "Alchemy",
	[13423] = "Alchemy",
	[13463] = "Alchemy",
	[13464] = "Alchemy",
	[13465] = "Alchemy",
	[13466] = "Alchemy",
	[13467] = "Alchemy,Engineering",
	[13468] = "Alchemy,Tailoring",
	[13503] = "Alchemy",
	[13510] = "Blacksmithing",
	[13512] = "Blacksmithing",
	[13754] = "Cooking",
	[13755] = "Cooking",
	[13756] = "Cooking",
	[13757] = "Cooking",
	[13758] = "Cooking",
	[13759] = "Cooking",
	[13760] = "Cooking",
	[13888] = "Cooking",
	[13889] = "Cooking",
	[13893] = "Cooking",
	[13926] = "Enchanting,Tailoring",
	[14044] = "Leatherworking",
	[14047] = "Blacksmithing,Engineering,First Aid,Leatherworking,Tailoring",
	[14048] = "Leatherworking,Tailoring",
	[14227] = "Engineering,Leatherworking,Tailoring",
	[14256] = "Leatherworking,Tailoring",
	[14341] = "Leatherworking,Tailoring",
	[14342] = "Leatherworking,Tailoring",
	[14343] = "Enchanting",
	[14344] = "Enchanting,Tailoring",
	[15407] = "Engineering,Leatherworking",
	[15408] = "Leatherworking",
	[15409] = "Leatherworking",
	[15410] = "Leatherworking",
	[15412] = "Leatherworking",
	[15414] = "Leatherworking",
	[15415] = "Leatherworking",
	[15416] = "Leatherworking",
	[15417] = "Blacksmithing,Leatherworking",
	[15419] = "Leatherworking",
	[15992] = "Engineering",
	[15994] = "Engineering",
	[16000] = "Engineering",
	[16006] = "Engineering",
	[16202] = "Enchanting",
	[16203] = "Enchanting,Tailoring",
	[16204] = "Enchanting",
	[16206] = "Enchanting",
	[16207] = "Enchanting",
	[17010] = "Blacksmithing,Engineering,Leatherworking,Mining,Tailoring",
	[17011] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[17012] = "Blacksmithing,Leatherworking,Tailoring",
	[17020] = "Engineering",
	[17034] = "Enchanting",
	[17035] = "Enchanting",
	[17056] = "Leatherworking",
	[17194] = "Cooking",
	[17196] = "Cooking",
	[17202] = "Engineering",
	[17203] = "Blacksmithing",
	[18232] = "Engineering",
	[18240] = "Leatherworking,Tailoring",
	[18255] = "Cooking",
	[18256] = "Alchemy,Enchanting",
	[18335] = "Jewelcrafting",
	[18512] = "Leatherworking",
	[18562] = "Mining",
	[18567] = "Mining",
	[18631] = "Engineering",
	[19441] = "First Aid",
	[19726] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[19767] = "Leatherworking",
	[19768] = "Leatherworking",
	[19774] = "Blacksmithing",
	[19943] = "Alchemy",
	[20381] = "Leatherworking",
	[20424] = "Cooking",
	[20498] = "Leatherworking",
	[20500] = "Leatherworking",
	[20501] = "Leatherworking",
	[20520] = "Blacksmithing,Tailoring",
	[20725] = "Blacksmithing,Enchanting",
	[20816] = "Engineering,Jewelcrafting",
	[20817] = "Jewelcrafting",
	[20963] = "Jewelcrafting",
	[21024] = "Cooking",
	[21071] = "Cooking",
	[21153] = "Cooking",
	[21752] = "Jewelcrafting",
	[21840] = "Engineering,Tailoring",
	[21842] = "Tailoring",
	[21844] = "Leatherworking,Tailoring",
	[21845] = "Tailoring",
	[21877] = "Blacksmithing,Engineering,First Aid,Tailoring",
	[21881] = "Tailoring",
	[21882] = "Tailoring",
	[21884] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Mining,Tailoring",
	[21885] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[21886] = "Alchemy,Blacksmithing,Engineering,Inscription,Jewelcrafting,Leatherworking,Tailoring",
	[21887] = "Blacksmithing,Engineering,Leatherworking,Tailoring",
	[21929] = "Alchemy,Engineering,Jewelcrafting",
	[22202] = "Blacksmithing",
	[22203] = "Blacksmithing",
	[22445] = "Blacksmithing,Enchanting,Engineering,Leatherworking,Tailoring",
	[22446] = "Enchanting,Tailoring",
	[22448] = "Enchanting,Engineering,Leatherworking",
	[22449] = "Blacksmithing,Enchanting,Engineering",
	[22450] = "Blacksmithing,Enchanting,Leatherworking,Tailoring",
	[22451] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[22452] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Mining,Tailoring",
	[22456] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[22457] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[22461] = "Enchanting",
	[22462] = "Enchanting",
	[22463] = "Enchanting",
	[22573] = "Alchemy,Blacksmithing,Engineering",
	[22574] = "Alchemy,Engineering",
	[22577] = "Cooking",
	[22578] = "Alchemy,Jewelcrafting",
	[22644] = "Cooking",
	[22682] = "Blacksmithing,Leatherworking,Tailoring",
	[22785] = "Alchemy",
	[22786] = "Alchemy",
	[22787] = "Alchemy",
	[22789] = "Alchemy",
	[22790] = "Alchemy",
	[22791] = "Alchemy,Enchanting",
	[22792] = "Alchemy,Enchanting",
	[22793] = "Alchemy",
	[22794] = "Alchemy,Tailoring",
	[22824] = "Blacksmithing",
	[22829] = "Engineering",
	[22831] = "Blacksmithing",
	[22832] = "Engineering",
	[23077] = "Alchemy,Engineering,Jewelcrafting",
	[23079] = "Alchemy,Engineering,Jewelcrafting",
	[23107] = "Alchemy,Jewelcrafting",
	[23112] = "Alchemy,Engineering,Jewelcrafting,Tailoring",
	[23117] = "Alchemy,Jewelcrafting",
	[23424] = "Mining",
	[23425] = "Mining",
	[23426] = "Mining",
	[23427] = "Mining",
	[23436] = "Engineering,Jewelcrafting",
	[23437] = "Engineering,Jewelcrafting",
	[23438] = "Engineering,Jewelcrafting",
	[23439] = "Engineering,Jewelcrafting",
	[23440] = "Engineering,Jewelcrafting",
	[23441] = "Engineering,Jewelcrafting",
	[23445] = "Blacksmithing,Engineering,Jewelcrafting,Mining",
	[23446] = "Blacksmithing,Engineering,Jewelcrafting,Mining",
	[23447] = "Blacksmithing,Jewelcrafting,Mining",
	[23448] = "Blacksmithing,Engineering,Jewelcrafting",
	[23449] = "Blacksmithing,Engineering,Jewelcrafting,Mining",
	[23563] = "Blacksmithing",
	[23564] = "Blacksmithing",
	[23571] = "Alchemy,Blacksmithing,Enchanting,Jewelcrafting,Leatherworking,Tailoring",
	[23572] = "Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[23573] = "Blacksmithing,Engineering,Jewelcrafting,Mining",
	[23676] = "Cooking",
	[23781] = "Engineering",
	[23782] = "Alchemy,Engineering",
	[23783] = "Engineering",
	[23784] = "Engineering",
	[23785] = "Engineering",
	[23786] = "Engineering",
	[23787] = "Engineering",
	[23793] = "Blacksmithing,Engineering,Leatherworking",
	[23826] = "Engineering",
	[24243] = "Jewelcrafting",
	[24271] = "Engineering,Tailoring",
	[24272] = "Engineering,Tailoring",
	[24477] = "Cooking",
	[24478] = "Jewelcrafting",
	[24479] = "Jewelcrafting",
	[25649] = "Leatherworking",
	[25699] = "Leatherworking",
	[25700] = "Leatherworking",
	[25707] = "Leatherworking",
	[25708] = "Leatherworking",
	[25719] = "Leatherworking",
	[25843] = "Enchanting",
	[25844] = "Enchanting",
	[25845] = "Enchanting",
	[25867] = "Alchemy,Jewelcrafting",
	[25868] = "Alchemy,Jewelcrafting",
	[27422] = "Cooking",
	[27425] = "Cooking",
	[27429] = "Cooking",
	[27435] = "Cooking",
	[27437] = "Cooking",
	[27438] = "Cooking",
	[27439] = "Cooking",
	[27503] = "Blacksmithing",
	[27515] = "Cooking",
	[27516] = "Cooking",
	[27668] = "Cooking",
	[27669] = "Cooking",
	[27671] = "Cooking",
	[27674] = "Cooking",
	[27676] = "Cooking",
	[27677] = "Cooking",
	[27678] = "Cooking",
	[27681] = "Cooking",
	[27682] = "Cooking",
	[27860] = "Jewelcrafting",
	[28425] = "Blacksmithing",
	[28426] = "Blacksmithing",
	[28428] = "Blacksmithing",
	[28429] = "Blacksmithing",
	[28431] = "Blacksmithing",
	[28432] = "Blacksmithing",
	[28434] = "Blacksmithing",
	[28435] = "Blacksmithing",
	[28437] = "Blacksmithing",
	[28438] = "Blacksmithing",
	[28440] = "Blacksmithing",
	[28441] = "Blacksmithing",
	[28483] = "Blacksmithing",
	[28484] = "Blacksmithing",
	[29539] = "Leatherworking",
	[29547] = "Leatherworking",
	[29548] = "Leatherworking",
	[30183] = "Alchemy,Blacksmithing,Leatherworking,Tailoring",
	[30816] = "Cooking",
	[30817] = "Cooking",
	[31079] = "Jewelcrafting",
	[31670] = "Cooking",
	[31671] = "Cooking",
	[32227] = "Jewelcrafting",
	[32228] = "Jewelcrafting",
	[32229] = "Jewelcrafting",
	[32230] = "Jewelcrafting",
	[32231] = "Jewelcrafting",
	[32249] = "Jewelcrafting",
	[32423] = "Engineering",
	[32428] = "Blacksmithing,Leatherworking,Tailoring",
	[33447] = "Alchemy",
	[33448] = "Alchemy",
	[33470] = "Engineering,First Aid,Tailoring",
	[33567] = "Leatherworking",
	[33568] = "Leatherworking",
	[33823] = "Cooking",
	[33824] = "Cooking",
	[34052] = "Enchanting,Engineering,Jewelcrafting,Tailoring",
	[34054] = "Blacksmithing,Enchanting,Jewelcrafting,Tailoring",
	[34055] = "Enchanting,Leatherworking",
	[34057] = "Enchanting,Leatherworking",
	[34113] = "Engineering",
	[34249] = "Engineering",
	[34412] = "Cooking",
	[34664] = "Blacksmithing,Jewelcrafting,Leatherworking,Tailoring",
	[34736] = "Cooking",
	[35128] = "Blacksmithing,Jewelcrafting",
	[35562] = "Cooking",
	[35622] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Tailoring",
	[35623] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking",
	[35624] = "Alchemy,Blacksmithing,Jewelcrafting,Leatherworking,Mining,Tailoring",
	[35625] = "Alchemy,Blacksmithing,Inscription,Jewelcrafting,Leatherworking,Tailoring",
	[35627] = "Alchemy,Blacksmithing,Engineering,Inscription,Jewelcrafting,Leatherworking,Mining,Tailoring",
	[35948] = "Cooking",
	[35949] = "Cooking",
	[36782] = "Cooking",
	[36783] = "Jewelcrafting,Tailoring",
	[36784] = "Jewelcrafting,Tailoring",
	[36860] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Leatherworking,Mining,Tailoring",
	[36901] = "Alchemy",
	[36903] = "Alchemy",
	[36904] = "Alchemy",
	[36905] = "Alchemy",
	[36906] = "Alchemy",
	[36907] = "Alchemy",
	[36908] = "Alchemy,Tailoring",
	[36909] = "Mining",
	[36910] = "Mining",
	[36912] = "Mining",
	[36913] = "Alchemy,Blacksmithing,Engineering",
	[36916] = "Blacksmithing,Engineering",
	[36917] = "Alchemy,Jewelcrafting",
	[36918] = "Alchemy,Jewelcrafting",
	[36919] = "Jewelcrafting,Tailoring",
	[36920] = "Engineering,Jewelcrafting",
	[36921] = "Alchemy,Engineering,Jewelcrafting",
	[36922] = "Engineering,Jewelcrafting,Tailoring",
	[36923] = "Alchemy,Jewelcrafting",
	[36924] = "Alchemy,Jewelcrafting",
	[36925] = "Blacksmithing,Jewelcrafting,Tailoring",
	[36926] = "Jewelcrafting",
	[36927] = "Alchemy,Engineering,Jewelcrafting",
	[36928] = "Jewelcrafting",
	[36929] = "Alchemy,Jewelcrafting",
	[36930] = "Alchemy,Jewelcrafting,Tailoring",
	[36931] = "Jewelcrafting",
	[36932] = "Alchemy,Jewelcrafting",
	[36933] = "Alchemy,Jewelcrafting",
	[36934] = "Jewelcrafting,Tailoring",
	[37101] = "Inscription",
	[37663] = "Blacksmithing,Engineering",
	[37700] = "Blacksmithing,Leatherworking",
	[37701] = "Alchemy,Blacksmithing,Engineering,Jewelcrafting,Tailoring",
	[37702] = "Alchemy,Blacksmithing,Engineering,Tailoring",
	[37703] = "Alchemy,Blacksmithing,Engineering,Leatherworking,Tailoring",
	[37704] = "Alchemy,Tailoring",
	[37705] = "Alchemy,Blacksmithing,Engineering,Leatherworking",
	[37921] = "Alchemy",
	[38425] = "Leatherworking,Tailoring",
	[38426] = "Tailoring",
	[38557] = "Leatherworking",
	[38558] = "Leatherworking",
	[38561] = "Leatherworking",
	[39151] = "Inscription",
	[39334] = "Inscription",
	[39338] = "Inscription",
	[39339] = "Inscription",
	[39340] = "Inscription",
	[39341] = "Inscription",
	[39342] = "Inscription",
	[39343] = "Inscription",
	[39354] = "Inscription",
	[39469] = "Inscription",
	[39501] = "Inscription",
	[39502] = "Inscription",
	[39681] = "Engineering",
	[39682] = "Engineering",
	[39683] = "Engineering",
	[39684] = "Engineering",
	[39690] = "Engineering",
	[39774] = "Inscription",
	[39970] = "Alchemy",
	[40195] = "Alchemy",
	[40199] = "Alchemy",
	[40411] = "Alchemy",
	[40533] = "Engineering",
	[40769] = "Engineering",
	[41146] = "Engineering",
	[41163] = "Blacksmithing,Engineering,Jewelcrafting,Mining",
	[41245] = "Blacksmithing",
	[41266] = "Jewelcrafting",
	[41334] = "Jewelcrafting",
	[41355] = "Blacksmithing",
	[41510] = "Tailoring",
	[41511] = "Tailoring",
	[41520] = "Tailoring",
	[41593] = "Tailoring",
	[41594] = "Tailoring",
	[41595] = "Tailoring",
	[41745] = "Enchanting",
	[41800] = "Cooking",
	[41801] = "Cooking",
	[41802] = "Cooking",
	[41803] = "Cooking",
	[41805] = "Cooking",
	[41806] = "Cooking",
	[41807] = "Cooking",
	[41808] = "Cooking",
	[41809] = "Cooking",
	[41810] = "Cooking",
	[41812] = "Cooking",
	[41813] = "Cooking",
	[41814] = "Alchemy",
	[42225] = "Jewelcrafting",
	[42253] = "Tailoring",
	[43007] = "Cooking",
	[43009] = "Cooking",
	[43010] = "Cooking",
	[43011] = "Cooking",
	[43012] = "Cooking",
	[43013] = "Cooking",
	[43102] = "Blacksmithing,Engineering,Inscription,Jewelcrafting,Leatherworking,Tailoring",
	[43103] = "Inscription",
	[43104] = "Inscription",
	[43105] = "Inscription",
	[43106] = "Inscription",
	[43107] = "Inscription",
	[43108] = "Inscription",
	[43109] = "Inscription",
	[43115] = "Inscription",
	[43116] = "Inscription",
	[43117] = "Inscription",
	[43118] = "Inscription",
	[43119] = "Inscription",
	[43120] = "Inscription",
	[43121] = "Inscription",
	[43122] = "Inscription",
	[43123] = "Inscription",
	[43124] = "Inscription",
	[43125] = "Inscription",
	[43126] = "Inscription",
	[43127] = "Inscription",
	[43501] = "Cooking",
	[44128] = "Engineering,Leatherworking",
	[44499] = "Engineering",
	[44500] = "Engineering",
	[44501] = "Engineering",
	[44834] = "Cooking",
	[44835] = "Cooking",
	[44853] = "Cooking",
	[44854] = "Cooking",
	[44855] = "Cooking",
	[44958] = "Alchemy",
	[45087] = "Blacksmithing,Leatherworking,Tailoring",
	[46784] = "Cooking",
	[46793] = "Cooking",
	[46796] = "Cooking",
	[46797] = "Cooking",
	[47556] = "Blacksmithing,Leatherworking,Tailoring",
	[49908] = "Blacksmithing,Leatherworking,Tailoring",
}
