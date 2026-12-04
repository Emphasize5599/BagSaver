--[[

	Baganator integration for BagSaver.

	Baganator decides what counts as "junk" using whichever junk plugin is
	selected in its settings (Scrap, SellJunk, Vendor, Dejunk, ...). With no
	plugin selected it treats gray items that sell for something as junk.
	Baganator doesn't expose an "is this junk?" call, so BagSaver asks
	which plugin is active (Baganator.API.IsJunkPluginActive) and then runs
	the same check that plugin gives Baganator.

--]]

BagSaverBaganator = {}
local BB = BagSaverBaganator

-- Plugins captured as they register with Baganator (catches third-party plugins)
local capturedPlugins = {}
local capturedLabels = {}

if Baganator and Baganator.API and Baganator.API.RegisterJunkPlugin then
	hooksecurefunc(Baganator.API, "RegisterJunkPlugin", function(label, id, callback)
		if type(id) == "string" and type(callback) == "function" then
			capturedPlugins[id] = callback
			capturedLabels[id] = label
		end
	end)
end

-- Same checks Baganator's own Junk.lua registers for the addons it supports.
-- Used when the plugin registered before BagSaver could hook it. If the junk
-- addon isn't loaded the check errors, and BB.IsJunk falls back to gray items,
-- which is what Baganator itself shows in that case.
local builtInPlugins = {
	scrap = {
		label = "Scrap",
		check = function(bag, slot, itemID, itemLink)
			return Scrap:IsJunk(itemID, bag, slot)
		end,
	},
	selljunk = {
		label = "SellJunk",
		check = function(bag, slot, itemID, itemLink)
			return SellJunk:CheckItemIsJunk(itemLink, bag, slot)
		end,
	},
	vendor = {
		label = "Vendor",
		check = function(bag, slot, itemID, itemLink)
			return Vendor.EvaluateItem(bag, slot) ~= 0
		end,
	},
	dejunk = {
		label = "Dejunk",
		check = function(bag, slot, itemID, itemLink)
			return DejunkApi:IsJunk(bag, slot)
		end,
	},
	peddler = {
		label = "Peddler",
		check = function(bag, slot, itemID, itemLink)
			local id, uniqueItemID, isSoulbound = PeddlerAPI.getUniqueItemID(bag, slot)
			return uniqueItemID and PeddlerAPI.itemIsToBeSold(id, uniqueItemID, isSoulbound)
		end,
	},
}

function BB.IsAvailable()
	return Baganator ~= nil and Baganator.API ~= nil and Baganator.API.IsJunkPluginActive ~= nil
end

-- Returns the id of Baganator's active junk plugin, or "poor_quality" (its default)
function BB.GetActivePluginID()
	if not BB.IsAvailable() then
		return nil
	end
	local isActive = Baganator.API.IsJunkPluginActive
	if isActive("none") then
		return "none"
	end
	for id in pairs(capturedPlugins) do
		if isActive(id) then
			return id
		end
	end
	for id in pairs(builtInPlugins) do
		if isActive(id) then
			return id
		end
	end
	return "poor_quality"
end

function BB.GetActivePluginLabel()
	local id = BB.GetActivePluginID()
	if id == nil then
		return "Baganator not loaded"
	elseif id == "poor_quality" then
		return "gray items (Baganator default)"
	elseif id == "none" then
		return "none (junk disabled in Baganator)"
	end
	return capturedLabels[id] or (builtInPlugins[id] and builtInPlugins[id].label) or id
end

local function IsPoorQualityJunk(item)
	return item.quality == 0 and not item.hasNoValue
end

-- item is a BagSaver item table (bag, slot, id, link, quality, hasNoValue...)
function BB.IsJunk(item)
	local id = BB.GetActivePluginID()
	if id == nil or id == "none" then
		return false
	end

	local callback = capturedPlugins[id] or (builtInPlugins[id] and builtInPlugins[id].check)
	if id == "poor_quality" or callback == nil then
		return IsPoorQualityJunk(item)
	end

	local ok, result = pcall(callback, item.bag, item.slot, item.id, item.link)
	if not ok then
		-- The junk addon errored or isn't loaded; fall back like Baganator does
		return IsPoorQualityJunk(item)
	end
	return result == true
end
