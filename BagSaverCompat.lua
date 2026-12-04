--[[

	Compatibility layer for BagSaver.
	Lets the addon run on Mists of Pandaria Classic (5.5.x) as well as
	newer clients, by wrapping APIs that moved into C_* namespaces and by
	providing stable item class/subclass IDs even when an Enum entry
	doesn't exist on this client (e.g. Warglaive in MoP).

--]]

BagSaverCompat = {}
local C = BagSaverCompat

-- WoW Forever reports interface 16001 (client 1.60.x). It follows Classic Era
-- class rules (weapon proficiencies, ammo, quivers), not MoP's.
local tocVersion = select(4, GetBuildInfo()) or 0
C.IsForever = tocVersion >= 16000 and tocVersion < 20000

-- Stable item class / subclass IDs (these numbers have not changed since 7.0)
local function withEnum(enumTable, fallback)
	local t = {}
	for k, v in pairs(fallback) do t[k] = v end
	if enumTable then
		for k, v in pairs(enumTable) do t[k] = v end
	end
	return t
end

C.ItemClass = withEnum(Enum and Enum.ItemClass, {
	Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4,
	Reagent = 5, Projectile = 6, Tradegoods = 7, Recipe = 9, Quiver = 11,
	Questitem = 12, Key = 13, Miscellaneous = 15, Glyph = 16, Battlepet = 17,
})

C.WeaponSubclass = withEnum(Enum and Enum.ItemWeaponSubclass, {
	Axe1H = 0, Axe2H = 1, Bows = 2, Guns = 3, Mace1H = 4, Mace2H = 5,
	Polearm = 6, Sword1H = 7, Sword2H = 8, Warglaive = 9, Staff = 10,
	Bearclaw = 11, Catclaw = 12, Unarmed = 13, Generic = 14, Dagger = 15,
	Thrown = 16, Obsolete3 = 17, Crossbow = 18, Wand = 19, Fishingpole = 20,
})

C.ArmorSubclass = withEnum(Enum and Enum.ItemArmorSubclass, {
	Generic = 0, Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Cosmetic = 5,
	Shield = 6, Libram = 7, Idol = 8, Totem = 9, Sigil = 10, Relic = 11,
})

-- Every class token BagSaver knows about, whether or not this client has it
C.ClassTokens = {
	"WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT",
	"SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER",
}

-- Item info
C.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
C.GetItemClassInfo = (C_Item and C_Item.GetItemClassInfo) or GetItemClassInfo
C.GetItemSubClassInfo = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo

function C.GetItemQualityColor(quality)
	if C_Item and C_Item.GetItemQualityColor then
		local r, g, b = C_Item.GetItemQualityColor(quality)
		if r then return r, g, b end
	end
	if GetItemQualityColor then
		local r, g, b = GetItemQualityColor(quality)
		if r then return r, g, b end
	end
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

-- Containers (C_Container exists on MoP Classic; old globals are the fallback)
local CC = C_Container or {}
C.GetContainerNumSlots = CC.GetContainerNumSlots or GetContainerNumSlots
C.GetContainerNumFreeSlots = CC.GetContainerNumFreeSlots or GetContainerNumFreeSlots
C.GetContainerItemID = CC.GetContainerItemID or GetContainerItemID
C.GetContainerItemLink = CC.GetContainerItemLink or GetContainerItemLink
C.PickupContainerItem = CC.PickupContainerItem or PickupContainerItem
C.UseContainerItem = CC.UseContainerItem or UseContainerItem

-- Always returns a table like C_Container.GetContainerItemInfo does
function C.GetContainerItemInfo(bag, slot)
	if CC.GetContainerItemInfo then
		return CC.GetContainerItemInfo(bag, slot)
	end
	local icon, count, locked, quality, readable, lootable, link, isFiltered, noValue, itemID, isBound = GetContainerItemInfo(bag, slot)
	if not icon then return nil end
	return {
		iconFileID = icon, stackCount = count, isLocked = locked, quality = quality,
		hyperlink = link, hasNoValue = noValue, itemID = itemID, isBound = isBound,
	}
end

-- AddOns
local CA = C_AddOns or {}
C.GetAddOnInfo = CA.GetAddOnInfo or GetAddOnInfo
C.GetAddOnMetadata = CA.GetAddOnMetadata or GetAddOnMetadata
C.IsAddOnLoaded = CA.IsAddOnLoaded or IsAddOnLoaded

-- Tooltip scanning: returns an array of left-side line texts for a bag slot
local scanTip
function C.GetBagItemTooltipLines(bag, slot)
	local lines = {}
	if C_TooltipInfo and C_TooltipInfo.GetBagItem then
		local data = C_TooltipInfo.GetBagItem(bag, slot)
		if data and data.lines then
			if TooltipUtil and TooltipUtil.SurfaceArgs then
				TooltipUtil.SurfaceArgs(data)
			end
			for _, line in ipairs(data.lines) do
				if TooltipUtil and TooltipUtil.SurfaceArgs then
					TooltipUtil.SurfaceArgs(line)
				end
				if line.leftText then
					table.insert(lines, line.leftText)
				end
			end
			return lines
		end
	end

	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "BagSaverScanTooltip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	scanTip:ClearLines()
	scanTip:SetBagItem(bag, slot)
	for i = 1, scanTip:NumLines() do
		local fs = _G["BagSaverScanTooltipTextLeft" .. i]
		local text = fs and fs:GetText()
		if text then
			table.insert(lines, text)
		end
	end
	scanTip:Hide()
	return lines
end

-- Tooltip lines for a unit ("target", "mouseover"), e.g. to spot "Skinnable"
function C.GetUnitTooltipLines(unit)
	local lines = {}
	if C_TooltipInfo and C_TooltipInfo.GetUnit then
		local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
		if ok and data and data.lines then
			for _, line in ipairs(data.lines) do
				if TooltipUtil and TooltipUtil.SurfaceArgs then pcall(TooltipUtil.SurfaceArgs, line) end
				if line.leftText then table.insert(lines, line.leftText) end
			end
			return lines
		end
	end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "BagSaverScanTooltip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	scanTip:ClearLines()
	pcall(scanTip.SetUnit, scanTip, unit)
	for i = 1, scanTip:NumLines() do
		local fs = _G["BagSaverScanTooltipTextLeft" .. i]
		local text = fs and fs:GetText()
		if text then table.insert(lines, text) end
	end
	scanTip:Hide()
	return lines
end

-- Money formatting
function C.FormatMoney(money)
	money = math.floor(money or 0)
	if GetCoinTextureString then
		return GetCoinTextureString(money)
	end
	local gold = math.floor(money / 10000)
	local silver = math.floor((money % 10000) / 100)
	local copper = money % 100
	if gold > 0 then
		return format("%dg %ds %dc", gold, silver, copper)
	elseif silver > 0 then
		return format("%ds %dc", silver, copper)
	end
	return format("%dc", copper)
end

-- Settings panel registration (new Settings API with old InterfaceOptions fallback)
C.settingsCategory = nil

function C.RegisterSettingsPanels(mainPanel, subPanels)
	if Settings and Settings.RegisterCanvasLayoutCategory then
		local category = Settings.RegisterCanvasLayoutCategory(mainPanel, mainPanel.name)
		for _, sub in ipairs(subPanels) do
			Settings.RegisterCanvasLayoutSubcategory(category, sub, sub.name)
		end
		Settings.RegisterAddOnCategory(category)
		C.settingsCategory = category
	elseif InterfaceOptions_AddCategory then
		InterfaceOptions_AddCategory(mainPanel)
		for _, sub in ipairs(subPanels) do
			InterfaceOptions_AddCategory(sub)
		end
	end
end

function C.OpenSettings(name)
	if Settings and Settings.OpenToCategory and C.settingsCategory then
		local id = C.settingsCategory.GetID and C.settingsCategory:GetID() or C.settingsCategory.ID
		Settings.OpenToCategory(id)
	elseif InterfaceOptionsFrame_OpenToCategory then
		InterfaceOptionsFrame_OpenToCategory(name)
		InterfaceOptionsFrame_OpenToCategory(name) -- called twice to work around an old Blizzard bug
	end
end
