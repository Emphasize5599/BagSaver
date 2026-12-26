--[[

	BagSaver addon.
	Primary functions are auto-selling unwanted items
	to a vendor, finding the least valuable item in
	your bags to discard and more.
	Author: SeTec42
	Mists of Pandaria Classic port + Baganator junk integration (public domain, like the original)

--]]


--[[ Globals --]]
BagSaverConfig = {}
BINDING_CATEGORY_BAGSAVER = "BagSaver"
BINDING_HEADER_BAGSAVER = "BagSaver"
BINDING_NAME_BAGSAVER_TRASH = "Trash least valuable junk"
--Namespace for addon functions
BagSaver = {}

local C = BagSaverCompat
local WS = C.WeaponSubclass

--[[ Main addon frame creation and main local vars ]]--
local BagSaverFrame = CreateFrame("Frame", "BagSaverFrame", UIParent)

local DefaultConfig = {}
local RegisteredEvents = {}
BagSaverFrame:SetScript("OnEvent", function (self, event, ...) if (RegisteredEvents[event]) then return RegisteredEvents[event](self, event, ...) end end)

local merchantOpen = false

--[[ Event Handlers --]]

function RegisteredEvents:ADDON_LOADED(event, addon, ...)
	if (addon == "BagSaver") then
		SLASH_BAGSAVER1, SLASH_BAGSAVER2 = '/bagsaver', '/bs'
		SlashCmdList["BAGSAVER"] = function (msg, editbox)
			BagSaver.SlashCmdHandler(msg, editbox)
		end

		if type(BagSaverConfig) ~= "table" then
			BagSaverConfig = {}
		end
		--Use metatable to implement defaults, see http://www.lua.org/pil/13.4.1.html
		BagSaver.SeedConfig()
		setmetatable(BagSaverConfig, {__index = DefaultConfig})

		BagSaverUI.CreateConfigMenu()
	end
end

--[[ Settings are per character, but a new character starts with a copy of the
	settings you last changed on any character, instead of the defaults. Item
	keep lists and planned professions stay with their character. --]]
local PERSONAL = { keepItems = true, plannedProfessions = true, professionsAsked = true, seenProfessions = true, seeded = true,
	petDiet = true }
function BagSaver.SeedConfig()
	if next(BagSaverConfig) ~= nil then return false end
	BagSaverConfig.seeded = true
	if type(BagSaverShared) ~= "table" or type(BagSaverShared.config) ~= "table" then return false end
	for k, v in pairs(BagSaverShared.config) do
		if not PERSONAL[k] then BagSaverConfig[k] = v end
	end
	return true
end

function BagSaver.ShareConfig()
	local copy = {}
	for k, v in pairs(BagSaverConfig) do
		if not PERSONAL[k] and type(v) ~= "table" then copy[k] = v end
	end
	BagSaverShared = { config = copy, from = UnitName and UnitName("player") or nil }
end

function RegisteredEvents:PLAYER_LOGIN()
	-- Skills arrive a little after login
	C_Timer.After(5, function() BagSaver.CheckProfessions(); BagSaver.UpdatePetDiet() end)
end

-- Remember what your pet eats while it's out, for when it isn't.
function RegisteredEvents:UNIT_PET(event, unit)
	if unit == "player" then BagSaver.UpdatePetDiet() end
end

function RegisteredEvents:PET_UI_UPDATE()
	BagSaver.UpdatePetDiet()
end

function RegisteredEvents:SKILL_LINES_CHANGED()
	BagSaver.RefreshProfessions()
end

function RegisteredEvents:MERCHANT_SHOW()
	merchantOpen = true
	if BagSaver.GetConfigValue("autoSell") then
		-- Give bag data a moment to settle after the merchant opens
		C_Timer.After(0.2, function()
			if not merchantOpen then return end
			local itemsToSell, numItemsToSell = BagSaver.BagSearch(BagSaver.IsJunkItem)

			if numItemsToSell ~= 0 then
				BagSaver.SellItemsToVendor(itemsToSell)
			end
		end)
	end
end

function RegisteredEvents:MERCHANT_CLOSED()
	merchantOpen = false
	BagSaver.StopSelling()
end

-- Modern clients (including MoP Classic) pass (errorType, message)
function RegisteredEvents:UI_ERROR_MESSAGE(event, errorType, message)
	if type(errorType) == "string" and message == nil then
		message = errorType -- very old clients passed only the message
	end
	if message == INVENTORY_FULL or message == ERR_INV_FULL then
		-- Looting a corpse: trade the cheapest stack for the loot, or leave it.
		local ok, handled = pcall(BagSaver.MakeRoomForLoot)
		if ok and handled then
			return
		end
		if BagSaver.GetConfigValue("autoTrashJunk") and BagSaver.AutoTrashOnFullBags() then
			return
		end
		if BagSaver.GetConfigValue("findDisposableItems") then
			if BagSaver.IsDisposableItemFrameShown() == false then
				local cheapest = BagSaver.FindLeastValuableStacks(3)
				if #cheapest > 0 then
					BagSaver.ShowDisposableItems(cheapest)
				end
			end
		end
	end
end

local lootOpen = false
function RegisteredEvents:LOOT_OPENED()
	lootOpen = true
	BagSaver.lootSkipNoted = false
end
function RegisteredEvents:LOOT_CLOSED()
	lootOpen = false
	BagSaver.pendingLoot = nil
	BagSaver.DisarmLootTrade()
end
function BagSaver.SetLootOpen(v) lootOpen = v; BagSaver.lootSkipNoted = false end -- for tests
function BagSaver.IsLootOpen() return lootOpen end

function RegisteredEvents:QUEST_LOG_UPDATE()
	BagSaver.InvalidateQuestNeeds()
end
RegisteredEvents.QUEST_ACCEPTED = RegisteredEvents.QUEST_LOG_UPDATE
RegisteredEvents.QUEST_REMOVED = RegisteredEvents.QUEST_LOG_UPDATE

function RegisteredEvents:BAG_UPDATE(event,bagId)
	if BagSaver.GetNumFreeBagSlots() > 0 then
		for i,frame in pairs(BagSaverUI["DisposableItemFrames"]) do
			frame:Hide()
		end
	end
	BagSaver.QueueArmTrash()
end

-- Trades: when you click Trade with too little bag room for what you're
-- getting, make the room first (see MakeRoomForTrade).
local tradeHooked = false
function RegisteredEvents:TRADE_SHOW()
	if tradeHooked or not TradeFrameTradeButton then return end
	tradeHooked = true
	TradeFrameTradeButton:HookScript("PreClick", function() pcall(BagSaver.MakeRoomForTrade) end)
end

for k, v in pairs(RegisteredEvents) do
	pcall(BagSaverFrame.RegisterEvent, BagSaverFrame, k) -- some events don't exist on every client
end

--[[ Selling --]]

-- Selling everything in one frame can make the server drop some sales, so
-- items are sold a few at a time, like Baganator does.
local sellTicker = nil

function BagSaver.StopSelling()
	if sellTicker then
		sellTicker:Cancel()
		sellTicker = nil
	end
end

function BagSaver.SellItemsToVendor(items)
	BagSaver.StopSelling()

	local queue = {}
	for itemQuality=0,8 do
		for i,item in ipairs(items[itemQuality] or {}) do
			table.insert(queue, item)
		end
	end

	local totalProfit = 0
	local index = 1
	local perTick = 5

	local function finish()
		BagSaver.StopSelling()
		if totalProfit > 0 then
			print("Total profit from BagSaver auto-sell: " .. BagSaver.GetMoneyString(totalProfit))
		end
	end

	local function sellSome()
		if not merchantOpen then
			finish()
			return
		end
		local soldThisTick = 0
		while index <= #queue and soldThisTick < perTick do
			local item = queue[index]
			index = index + 1
			--Check to make sure the items haven't moved since we looked
			local info = C.GetContainerItemInfo(item.bag, item.slot)
			if info and info.hyperlink == item.link and not info.isLocked then
				local count = info.stackCount or item.count
				print("BagSaver auto-selling: " .. (count > 1 and (count .. "x ") or "") .. info.hyperlink .. " for: " .. BagSaver.GetMoneyString(item.value * count))
				totalProfit = totalProfit + (item.value * count)
				C.UseContainerItem(item.bag, item.slot)
				soldThisTick = soldThisTick + 1
			else
				print(item.link .. " has moved! Not attempting to sell")
			end
		end
		if index > #queue then
			finish()
		end
	end

	sellSome()
	if index <= #queue then
		sellTicker = C_Timer.NewTicker(0.3, sellSome)
	end
end

--[[ Discard helper --]]

-- items: array already sorted cheapest first
function BagSaver.ShowDisposableItems(items)
	local numItems = #items
	if BagSaverUI["DisposableItemFrames"][numItems] == nil then
		BagSaverUI["DisposableItemFrames"][numItems] = BagSaverUI.CreateDisposableItemFrame(numItems)
	end
	local itemFrame = BagSaverUI["DisposableItemFrames"][numItems]
	for i,item in ipairs(items) do
		if itemFrame.itemButtons[i] then
			BagSaverUI.SetItemButtonInfo(itemFrame.itemButtons[i],item)
		end
	end
	itemFrame:Show()
end

--[[ Items your quests need --]]

-- Everything the quests in your log still need, by item ID and by name.
-- Built from the quest log's own objectives ("Tough Wolf Meat: 3/8"), plus
-- Questie's database when it's installed (item objectives and items a quest
-- needs you to carry, like reagents for a turn-in). Rebuilt when the log changes.
local questNeeds = nil

function BagSaver.InvalidateQuestNeeds()
	questNeeds = nil
end

local function questieDB()
	local loader = rawget(_G, "QuestieLoader")
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
	local ok, db = pcall(loader.ImportModule, loader, "QuestieDB")
	if ok and type(db) == "table" and type(db.GetQuest) == "function" then return db end
end

local function addName(needs, text, questTitle)
	if type(text) ~= "string" then return end
	local name = text:match("^(.-):%s*%d+%s*/%s*%d+") or text:match("^(.-)%s*%(?%d+%s*/%s*%d+%)?$")
	if name and name ~= "" then
		needs.names[name:lower()] = questTitle or true
	end
end

function BagSaver.GetQuestNeeds()
	if questNeeds then return questNeeds end
	local needs = { ids = {}, names = {} }
	local qdb = questieDB()
	local n = 0
	if type(GetNumQuestLogEntries) == "function" then
		n = select(1, GetNumQuestLogEntries()) or 0
	elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
		n = C_QuestLog.GetNumQuestLogEntries() or 0
	end
	for i = 1, n do
		local title, isHeader, questID
		if type(GetQuestLogTitle) == "function" then
			local t, _, _, h, _, _, _, id = GetQuestLogTitle(i)
			title, isHeader, questID = t, h, id
		elseif C_QuestLog and C_QuestLog.GetInfo then
			local info = C_QuestLog.GetInfo(i)
			if info then title, isHeader, questID = info.title, info.isHeader, info.questID end
		end
		if title and not isHeader then
			-- The game's own objective lines
			local got = false
			if questID and C_QuestLog and type(C_QuestLog.GetQuestObjectives) == "function" then
				local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, questID)
				if ok and type(objectives) == "table" then
					for _, o in ipairs(objectives) do
						if o.type == "item" then addName(needs, o.text, title) end
						got = true
					end
				end
			end
			if not got and type(GetNumQuestLeaderBoards) == "function" and type(GetQuestLogLeaderBoard) == "function" then
				for j = 1, (GetNumQuestLeaderBoards(i) or 0) do
					local text, kind = GetQuestLogLeaderBoard(j, i)
					if kind == "item" then addName(needs, text, title) end
				end
			end
			-- Questie: item objectives and required source items
			if qdb and questID then
				local ok, quest = pcall(qdb.GetQuest, questID)
				if ok and type(quest) == "table" then
					for _, o in ipairs(quest.ObjectiveData or {}) do
						if o.Type == "item" and o.Id then needs.ids[o.Id] = title end
					end
					local src = quest.requiredSourceItems
					if type(src) == "table" then
						for _, itemID in ipairs(src) do needs.ids[itemID] = title end
					end
					if type(quest.objectives) == "table" and type(quest.objectives[3]) == "table" then
						for _, o in ipairs(quest.objectives[3]) do
							if type(o) == "table" and tonumber(o[1]) then needs.ids[o[1]] = title end
						end
					end
				end
			end
		end
	end
	questNeeds = needs
	return needs
end

-- Returns the quest title that needs this item, or nil.
function BagSaver.ItemIsNeededForQuest(item)
	if not item then return nil end
	local needs = BagSaver.GetQuestNeeds()
	if item.id and needs.ids[item.id] then return needs.ids[item.id] end
	if item.name and needs.names[item.name:lower()] then return needs.names[item.name:lower()] end
	return nil
end

--[[ Stack value (Auctionator) --]]

-- Per-item auction price from Auctionator (the price shown in your tooltips), or nil
function BagSaver.GetAuctionUnitPrice(item)
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if not api then return nil end
	if api.GetAuctionPriceByItemLink and item.link then
		local ok, price = pcall(api.GetAuctionPriceByItemLink, "BagSaver", item.link)
		if ok and type(price) == "number" and price > 0 then return price end
	end
	if api.GetAuctionPriceByItemID and item.id then
		local ok, price = pcall(api.GetAuctionPriceByItemID, "BagSaver", item.id)
		if ok and type(price) == "number" and price > 0 then return price end
	end
	return nil
end

-- Auction house economics (faction auction house, 24 hour listing).
-- Cut: the AH keeps 5% of the sale price.
-- Deposit: 15% of the stack's vendor value per 12 hours (Classic server
--   formula; Blizzard hasn't published Forever's rate), so 30% for 24 hours,
--   but never less than the minimum deposit.
-- Minimum deposit: 1 silver. Blizzard's Nov 10 hotfix lowers it to 1 copper
--   "with realm restarts"; until your realm has restarted it's still 1 silver.
--   /bs deposit <copper> changes it (e.g. /bs deposit 1 once it's 1 copper).
-- The deposit is counted as a cost even though it's refunded when the
-- auction sells: an unsold auction loses it, so the net assumes that risk.
BagSaver.AH_CUT = 0.05
BagSaver.AH_DEPOSIT_PER_12H = 0.15
BagSaver.AH_HOURS = 24
BagSaver.DEFAULT_MIN_DEPOSIT = 100 -- copper (1 silver)

function BagSaver.GetMinDeposit()
	local v = tonumber(BagSaver.GetConfigValue and BagSaver.GetConfigValue("minDeposit"))
	if v and v >= 0 then return v end
	return BagSaver.DEFAULT_MIN_DEPOSIT
end

function BagSaver.GetDepositEstimate(item)
	local vendorEach = (item and not item.hasNoValue and tonumber(item.value)) or 0
	local count = (item and tonumber(item.count)) or 1
	local deposit = math.floor(vendorEach * count * BagSaver.AH_DEPOSIT_PER_12H * (BagSaver.AH_HOURS / 12))
	return math.max(BagSaver.GetMinDeposit(), deposit)
end

-- What you'd actually pocket by auctioning the whole stack, or nil without an AH price.
function BagSaver.GetAuctionNet(item)
	if item.isSoulbound then return nil end
	local unit = BagSaver.GetAuctionUnitPrice(item)
	if not unit then return nil end
	return math.floor(unit * item.count * (1 - BagSaver.AH_CUT)) - BagSaver.GetDepositEstimate(item), unit
end

-- Does this stack count at its auction value? Only when AHledger says
-- "Auction it" and the stack meets FairPrice's sell speed minimum (its
-- "too slow below ... sell chance" setting). Without AHledger data it does,
-- as before. Otherwise it's valued at the vendor price.
function BagSaver.AuctionValueCounts(item)
	if not (AHledgerAPI and AHledgerAPI.GetPrice) or not item.id then return true end
	local verdict, pace = BagSaver.AHledgerVerdict(item.id, item.value)
	if verdict == nil then return true end
	if verdict ~= "auction" then return false end
	local FP = FairPrice
	local fastEnough
	if FP and FP.MeetsSellSpeed then
		local ok, meets = pcall(FP.MeetsSellSpeed, item.id, item.count or 1)
		if ok and meets ~= nil then fastEnough = meets end
	end
	if fastEnough == nil then fastEnough = pace == "fast" or pace == "steady" end
	return fastEnough or BagSaver.SlowButWorthIt(item)
end

--[[ Slow but worth it: the exception to the sell speed rules.
	Some items sell slowly but are worth far more on the AH than at a vendor
	(recipes, rare gear, uncommon reagents). A stack that fails the sell
	speed rules is still kept for the auction house when all of these hold:
	  - it sells at all: AHledger saw sales this past week
	  - relisting it every 48 hours, it has at least a 50% chance to sell
	    within 2 weeks (FairPrice's sell chance, from AHledger's pace and
	    what FairPrice learned from your scans)
	  - its auction value after the 5% cut is at least 3x the vendor price
	  - and at least 50s more than the vendor price
	Picked from your data (Nov 2026): of the 412 slow sellers you can loot
	by level 30, these keep 60, and every one of them comes out ahead even
	after paying deposits on the listings that expire and vendoring it if it
	never sells (expected gain 14s to ~695g, median about 2g30s). Rarity
	alone was a poor filter: "green or better" kept 377 slow items
	market-wide, 247 of them lose money on average (754g in all) and 105
	sold none at all that week. Needing recent sales does most of the work,
	and many valuable recipes are white.
	Settings: /bs worthit [on|off|ratio N|min <money>|chance N] --]]
BagSaver.WORTH_IT_LISTING_HOURS = 48
BagSaver.WORTH_IT_DAYS = 14
function BagSaver.SlowButWorthIt(item)
	if BagSaver.GetConfigValue("worthItException") == false then return false end
	if not item or not item.id or item.isSoulbound or item.isBound then return false end
	local api = AHledgerAPI
	if not (api and api.GetPrice) then return false end
	local ok, p = pcall(api.GetPrice, item.id)
	if not ok or type(p) ~= "table" then return false end
	local perDay, qty = tonumber(p.soldPerDay), tonumber(p.quantity) or 0
	if not perDay or perDay <= 0 then return false end
	local count = item.count or 1
	local unit = tonumber(p.median) or BagSaver.GetAuctionUnitPrice(item)
	if not unit then return false end
	local net = unit * count * (1 - BagSaver.AH_CUT)
	local vendor = (item.hasNoValue and 0 or (item.value or 0)) * count
	local ratio = tonumber(BagSaver.GetConfigValue("worthItRatio")) or 3
	local minGain = tonumber(BagSaver.GetConfigValue("worthItMin")) or 5000
	if net < ratio * vendor or net - vendor < minGain then return false end
	-- chance one 48h listing sells, then over 2 weeks of relisting
	local hours = BagSaver.WORTH_IT_LISTING_HOURS
	local c
	local FP = FairPrice
	if FP and FP.MeetsSellSpeed then
		local ok2, _, chance = pcall(FP.MeetsSellSpeed, item.id, count, hours)
		if ok2 then c = chance end
	end
	c = c or math.min(1, perDay * hours / 24 / (qty + math.max(1, count)))
	local tries = BagSaver.WORTH_IT_DAYS * 24 / hours
	local within = 1 - (1 - c) ^ tries
	local need = (tonumber(BagSaver.GetConfigValue("worthItChance")) or 50) / 100
	return within >= need, within
end

--[[ What auctioning a stack is worth on average, from AHledger's sales pace:
	list it for 48 hours at a time, up to 2 weeks; each listing sells with
	FairPrice's sell chance (or AHledger's sold/day against units listed),
	each expired one loses its deposit, and if it never sells the vendor
	gets it. A slow seller that's worth far more on the AH still counts for
	most of that (Strider Meat: 6s on the AH, 9c at a vendor, ~75% to sell
	in 2 weeks -> about 4s), instead of only its vendor price. nil without
	AHledger data. --]]
function BagSaver.ExpectedAuctionWorth(item, unit, vendorTotal)
	local api = AHledgerAPI
	if not (api and api.GetPrice and item and item.id and unit) then return nil end
	local ok, p = pcall(api.GetPrice, item.id)
	if not ok or type(p) ~= "table" then return nil end
	local perDay, qty = tonumber(p.soldPerDay), tonumber(p.quantity) or 0
	if not perDay then return nil end
	unit = tonumber(p.median) or unit -- AHledger's price, to match its pace
	local count = item.count or 1
	local hours = 48
	local c
	local FP = FairPrice
	if FP and FP.MeetsSellSpeed then
		local ok2, _, chance = pcall(FP.MeetsSellSpeed, item.id, count, hours)
		if ok2 then c = chance end
	end
	c = c or math.min(1, perDay * hours / 24 / (qty + math.max(1, count)))
	if perDay <= 0 then c = 0 end
	local N = unit * count * (1 - BagSaver.AH_CUT)
	local vendorEach = (not item.hasNoValue and tonumber(item.value)) or 0
	local d = math.max(BagSaver.GetMinDeposit(), math.floor(vendorEach * count * BagSaver.AH_DEPOSIT_PER_12H * (hours / 12)))
	local e, still = 0, 1
	for _ = 1, BagSaver.WORTH_IT_DAYS * 24 / hours do
		e = e + still * (c * N - (1 - c) * d)
		still = still * (1 - c)
	end
	return e + still * (vendorTotal or 0)
end

-- What a stack is worth to you: the better of selling it to a vendor and
-- auctioning the whole stack (after the AH cut and deposit) - the auction
-- side only when it sells fast enough (AuctionValueCounts).
-- Returns worth (copper) and where it came from: "ah", "vendor", "bound" or "noah".
-- Also sets item.ahNet, item.ahGross and item.worthAuctioning.
function BagSaver.GetStackWorth(item)
	local vendorTotal = (item.hasNoValue and 0 or (item.value or 0)) * item.count
	item.worthAuctioning = false
	if item.isSoulbound then
		return vendorTotal, "bound" -- can't be sold on the AH
	end
	local net, unit = BagSaver.GetAuctionNet(item)
	if net then
		item.ahNet, item.ahGross = net, unit * item.count
		item.ahTooSlow = nil
		if net > vendorTotal and net > 0 then
			-- whether selling rules treat it as an auction item
			if BagSaver.AuctionValueCounts(item) then item.worthAuctioning = true else item.ahTooSlow = true end
			-- what it's worth to you: the auction value weighed by how likely
			-- it is to sell (AHledger's pace), not all-or-nothing
			local ev = BagSaver.ExpectedAuctionWorth(item, unit, vendorTotal)
			if ev == nil then
				if item.worthAuctioning then return net, "ah" end
				return vendorTotal, "vendor"
			end
			if ev > vendorTotal then return math.floor(ev), "ah" end
		end
		return vendorTotal, "vendor"
	end
	return vendorTotal, "noah" -- Auctionator has no price for it yet
end

-- Can this stack be suggested for discarding?
local equipSetPrefix = (EQUIPMENT_SETS or "Equipment Sets: %s"):gsub("%%s.*", "")

-- Is this item saved in one of your equipment sets?
function BagSaver.ItemIsInEquipmentSet(item)
	if item.classID ~= C.ItemClass.Weapon and item.classID ~= C.ItemClass.Armor then
		return false
	end
	if item.inEquipSet == nil then
		item.inEquipSet = false
		for _, text in ipairs(C.GetBagItemTooltipLines(item.bag, item.slot)) do
			if text:sub(1, #equipSetPrefix) == equipSetPrefix then
				item.inEquipSet = true
				break
			end
		end
	end
	return item.inEquipSet
end

function BagSaver.IsDiscardCandidate(item)
	if item.quality > 2 then return false end -- never suggest blues/epics
	if BagSaverTables.ItemIsProtected(item) then return false end -- ammo, quivers, soul shards
	if BagSaver.ItemIsInEquipmentSet(item) then return false end
	if BagSaver.IsItemExcludedFromDisposal(item) then return false end
	if BagSaver.ItemIsCraftingTool(item) then return false end
	-- Items with no sell value and no AH price are usually quest items,
	-- hearthstones, keys etc.
	if (item.value or 0) <= 0 or item.hasNoValue then
		return BagSaver.GetAuctionUnitPrice(item) ~= nil
	end
	return true
end

-- The N stacks worth the least, cheapest first
function BagSaver.FindLeastValuableStacks(maxCount)
	local found = BagSaver.BagSearch(function(item, itemTable)
		if BagSaver.IsDiscardCandidate(item) then
			tinsert(itemTable[item.quality], item)
			return true
		end
		return false
	end)
	local all = {}
	for quality = 0, 8 do
		for _, item in ipairs(found[quality] or {}) do
			item.worth, item.worthSource = BagSaver.GetStackWorth(item)
			tinsert(all, item)
		end
	end
	table.sort(all, function(a, b)
		if a.worth ~= b.worth then return a.worth < b.worth end
		return (a.name or "") < (b.name or "")
	end)
	local result = {}
	for i = 1, math.min(maxCount or 3, #all) do
		result[i] = all[i]
	end
	return result
end

--[[ Auto-trash --]]

-- The least valuable stack BagSaver considers junk (same rules as auto-sell)
-- Returns the cheapest junk stack (by vendor/AH worth), plus a set of
-- "bag:slot" keys for every junk stack
-- How easy AHledger says an item is to auction: an item that's easier to sell
-- on the AH counts as worth more when choosing what to trash, so what goes
-- first is cheap AND hard to auction. 1 = can't or barely sells (or vendor it).
BagSaver.TRASH_EASE = {
	auction = { fast = 3, steady = 2, slow = 1.5, barely = 1 },
	either = { fast = 2, steady = 1.5, slow = 1.2, barely = 1 },
}
function BagSaver.AuctionEase(item)
	if not item or not item.id or item.isSoulbound or item.worthSource == "bound" then return 1 end
	local verdict, pace = BagSaver.AHledgerVerdict(item.id, item.value)
	local t = verdict and BagSaver.TRASH_EASE[verdict]
	return (t and pace and t[pace]) or 1
end

-- Lower goes first: the stack's worth times how easy it is to auction.
function BagSaver.TrashScore(item)
	item.ease = item.ease or BagSaver.AuctionEase(item)
	return (item.worth or 0) * item.ease
end

--[[ Safety limits on trashing: deleting gives you nothing, so only cheap
	stuff is ever deleted. Never green or better (sell those), and never a
	stack worth more than trashMaxWorth (default 1s; /bs trashmax <amount>).
	When nothing is cheap enough, BagSaver says so and you vendor instead.
	(Icicle Rod, a 34s green wand a hunter can't use, was once trashed as junk.) --]]
function BagSaver.TrashMaxWorth()
	local v = tonumber(BagSaver.GetConfigValue("trashMaxWorth"))
	return v or 100
end

function BagSaver.SafeToTrash(item)
	if not item or (item.quality or 0) >= 2 then return false end
	return (item.worth or 0) <= BagSaver.TrashMaxWorth()
end

function BagSaver.FindLeastValuableJunk()
	local junk = BagSaver.BagSearch(BagSaver.IsJunkItem)
	local cheapest = nil
	local junkSlots = {}
	local tooValuable = nil
	for quality = 0, 8 do
		for _, item in ipairs(junk[quality] or {}) do
			junkSlots[item.bag .. ":" .. item.slot] = true
			item.worth, item.worthSource = BagSaver.GetStackWorth(item)
			-- Junk that's worth posting on the AH is never trashed, nor anything valuable.
			if not item.worthAuctioning then
				if not BagSaver.SafeToTrash(item) then
					if not tooValuable or (item.worth or 0) < (tooValuable.worth or 0) then tooValuable = item end
				elseif cheapest == nil or BagSaver.TrashScore(item) < BagSaver.TrashScore(cheapest) then
					cheapest = item
				end
			end
		end
	end
	BagSaver.lastTooValuable = (not cheapest) and tooValuable or nil
	return cheapest, junkSlots
end

-- What to trash when bags are full: the cheapest junk, unless a gray/white
-- non-junk stack with a trustworthy value (an Auctionator price, or a
-- soulbound item's vendor price) is worth even less - then that goes instead.
-- Nothing that's worth auctioning (stack AH price after the 5% cut and the
-- deposit beats its vendor price) is ever trashed, and greens or better never are.
-- Returns nil when there's nothing safe to trash (the suggestion window handles that).
function BagSaver.PickTrashTarget()
	local junk, junkSlots = BagSaver.FindLeastValuableJunk()
	if not junk then
		return nil
	end
	if BagSaver.GetConfigValue("trashNonJunk") == false then
		return junk
	end
	local junkScore = BagSaver.TrashScore(junk)
	local best
	for _, item in ipairs(BagSaver.FindLeastValuableStacks(40)) do
		if item.worth >= junkScore then
			break -- sorted cheapest first, and ease is never below 1: nothing scores under the junk
		end
		local trusted = item.worthSource == "bound"
			or (item.worthSource == "vendor" and item.ahNet ~= nil)
		if trusted and item.quality <= 1 and not item.worthAuctioning and BagSaver.SafeToTrash(item)
			and not junkSlots[item.bag .. ":" .. item.slot] and not BagSaver.AHledgerSaysAuction(item) then
			local score = BagSaver.TrashScore(item)
			if score < junkScore and (not best or score < BagSaver.TrashScore(best)) then
				best = item
			end
		end
	end
	if best then
		best.cheaperThanJunk = junk
		return best
	end
	return junk
end

-- Deletes one item. Returns true if it's gone. WoW only lets addons delete
-- items during a key press or click, so outside of one this safely fails and
-- the item is put back where it was.
function BagSaver.TrashItem(item, quiet)
	if GetCursorInfo and GetCursorInfo() then
		return false -- you're holding something; don't interfere
	end
	local info = C.GetContainerItemInfo(item.bag, item.slot)
	if not info or info.hyperlink ~= item.link or info.isLocked then
		return false
	end
	-- Final safety check right before deleting: prices may have changed since it was picked.
	BagSaver.GetStackWorth(item)
	if (item.worthAuctioning and not item.forLoot) or (item.quality or 0) > 2
		or (item.forLoot and (item.worth or 0) >= item.forLoot) then
		return false
	end
	BagSaver.InvalidateQuestNeeds()
	if BagSaver.ItemIsNeededForQuest(item) then
		return false
	end
	C.PickupContainerItem(item.bag, item.slot)
	if not CursorHasItem() then
		return false
	end
	pcall(DeleteCursorItem)
	if CursorHasItem() then
		ClearCursor() -- blocked; put it back
		return false
	end
	local worth = item.worth or ((item.value or 0) * item.count)
	local msg = "BagSaver trashed " .. (item.count > 1 and (item.count .. "x ") or "") .. item.link
		.. " (worth " .. BagSaver.GetMoneyString(worth)
		.. (item.ahGross and (", AH stack " .. BagSaver.GetMoneyString(item.ahGross) .. " = "
			.. BagSaver.GetMoneyString(math.max(0, item.ahNet or 0)) .. " after cut and deposit") or "")
		.. ") to make room"
	if item.cheaperThanJunk then
		msg = msg .. " - it was worth less than your cheapest junk, " .. item.cheaperThanJunk.link
			.. " (" .. BagSaver.GetMoneyString(item.cheaperThanJunk.worth) .. ")"
	end
	print(msg)
	return true
end

-- Keybind / slash command: trash the least valuable junk right now
function BagSaver.TrashLeastValuableJunk()
	local item = BagSaver.PickTrashTarget()
	if not item then
		print("BagSaver: no junk to trash")
		return
	end
	if not BagSaver.TrashItem(item) then
		print("BagSaver couldn't trash " .. item.link .. " right now")
	end
end

--[[
	Fully automatic trashing.
	When your bags are full BagSaver picks your least valuable junk and
	"arms" it. An invisible frame watches your keyboard without blocking
	anything (every key still does what it normally does), and the next key
	you press - moving, casting, anything - is the key/mouse input WoW
	requires, so the junk gets deleted then. No window, no button.
--]]
local armedItem = nil
local armQueued = false

-- How many free slots to defend. With "keep a slot open" on, junk is cleared
-- when you're down to 1 free slot, so looting never fails with "Inventory is full".
function BagSaver.GetTrashThreshold()
	return BagSaver.GetConfigValue("keepOneSlotFree") and 1 or 0
end

local lastWarned = nil
function BagSaver.WarnNothingSafe()
	local v = BagSaver.lastTooValuable
	local key = v and v.link or "none"
	if key == lastWarned then return end
	lastWarned = key
	if v then
		print("BagSaver: bags full - nothing cheap enough to trash. " .. v.link .. " is junk but worth "
			.. BagSaver.GetMoneyString(v.worth or 0) .. ", so sell it at a vendor instead (/bs trashmax to change the limit)")
	else
		print("BagSaver: bags full - nothing cheap enough to trash. Visit a vendor.")
	end
end

function BagSaver.ArmTrash()
	armQueued = false
	if armedItem and armedItem.forLoot and BagSaver.IsLootOpen() then return end -- a loot trade is waiting
	armedItem = nil
	if not BagSaver.GetConfigValue("autoTrashJunk") then return end
	if BagSaver.GetNumFreeBagSlots() > BagSaver.GetTrashThreshold() then lastWarned = nil return end
	local item = BagSaver.PickTrashTarget()
	if not item then BagSaver.WarnNothingSafe() end
	BagSaver.SetArmedItem(item)
end

local lastAnnouncedLink = nil
function BagSaver.SetArmedItem(item)
	armedItem = item
	if item and item.link ~= lastAnnouncedLink then
		lastAnnouncedLink = item.link
		local state = BagSaver.GetNumFreeBagSlots() > 0 and "bags almost full" or "bags full"
		print("BagSaver: " .. state .. " - " .. item.link .. " (worth " .. BagSaver.GetMoneyString(item.worth or 0)
			.. ") will be trashed on your next key press or click")
	elseif not item then
		lastAnnouncedLink = nil
	end
end

-- The loot window closed: a trade waiting for your key press is off.
function BagSaver.DisarmLootTrade()
	if armedItem and armedItem.forLoot then BagSaver.SetArmedItem(nil) end
end

-- BAG_UPDATE fires in bursts; only re-check once things settle
function BagSaver.QueueArmTrash()
	if armQueued then return end
	armQueued = true
	C_Timer.After(0.3, BagSaver.ArmTrash)
end

function BagSaver.IsTrashArmed()
	return armedItem ~= nil
end

local function OnAnyInput()
	if not armedItem then return end
	local item = armedItem
	armedItem = nil
	if BagSaver.TrashItem(item) then
		BagSaver.LootPendingSoon()
	elseif not item.forLoot then
		BagSaver.QueueArmTrash() -- try again on a later key press
	end
end

-- Pressing other keys means you've moved on: close the destroy window and
-- the loot window it came with. (Esc already closes the destroy window.)
function BagSaver.OnKeyPress(key)
	local hadArmed = armedItem ~= nil
	OnAnyInput()
	if hadArmed then return end -- that press was the trade; keep looting
	if BagSaver.IsDisposableItemFrameShown() then
		for _, frame in pairs(BagSaverUI["DisposableItemFrames"]) do frame:Hide() end
		if lootOpen and CloseLoot then CloseLoot() end
	end
end

local keyListener = CreateFrame("Frame", "BagSaverKeyListener", UIParent)
keyListener:EnableKeyboard(true)
if keyListener.SetPropagateKeyboardInput then
	keyListener:SetPropagateKeyboardInput(true) -- never eat your key presses
end
keyListener:SetScript("OnKeyDown", function(_, key) BagSaver.OnKeyPress(key) end)
BagSaver.OnAnyInput = OnAnyInput

-- Mouse clicks in the game world count as the input WoW requires too, so the
-- click that opens a corpse or node frees a slot before the loot arrives.
-- HookScript only watches; it never changes what your click does.
if WorldFrame and WorldFrame.HookScript then
	pcall(WorldFrame.HookScript, WorldFrame, "OnMouseDown", OnAnyInput)
end

-- Bags just filled up (e.g. a loot failed). Try right away, otherwise arm for
-- the next key press. Returns true if junk was found.
function BagSaver.AutoTrashOnFullBags()
	local item = BagSaver.PickTrashTarget()
	if not item then
		BagSaver.WarnNothingSafe()
		return false
	end
	if not BagSaver.TrashItem(item) then
		BagSaver.SetArmedItem(item)
	end
	return true
end

--[[ Bags full while looting a corpse
	BagSaver compares the best thing left on the corpse with the cheapest
	stack in your bags, both valued the same way (GetStackWorth: auction value
	only when AHledger says "Auction it" and it meets FairPrice's sell speed
	minimum, otherwise vendor value). If the loot is worth more, the cheaper
	stack is trashed - on your next key press or click if WoW needs one - and
	the loot is picked up. If not, the loot is left and nothing pops up.
	Quest items always count as worth more. Greens or better in your bags,
	and anything protected (quest, profession, food/water, ammo, gear sets),
	are never traded away. A corpse you can skin (or herb/mine/salvage) is
	left to the usual full-bag handling, since it has to be emptied first.
	Bags filling up any other way (a quest reward, the mail) works as before.
	/bs lootcheck off turns this off. --]]
local GATHER_LINES = {
	{ UNIT_SKINNABLE_LEATHER or "Skinnable", "Skinning" },
	{ UNIT_SKINNABLE_HERB or "Requires Herbalism", "Herbalism" },
	{ UNIT_SKINNABLE_ROCK or "Requires Mining", "Mining" },
	{ UNIT_SKINNABLE_BOLTS or "Requires Engineering", "Engineering" },
}

-- In dungeons WoW Forever hands addons "secret" GUIDs and tooltip text that
-- can't be used as table keys or searched; skip those.
local function isSecret(v) return issecretvalue ~= nil and issecretvalue(v) end

function BagSaver.LootSourceGatherable()
	local ok, res = pcall(BagSaver.LootSourceGatherableUnsafe)
	if not ok then return true end -- can't tell: leave it to the usual full-bag handling
	return res
end

function BagSaver.LootSourceGatherableUnsafe()
	local sources = {}
	if GetLootSourceInfo and GetNumLootItems then
		for i = 1, GetNumLootItems() do
			local ok, guid = pcall(GetLootSourceInfo, i)
			if ok and guid and not isSecret(guid) then sources[guid] = true end
		end
	end
	local known = BagSaver.KnownProfessions()
	local knowsAny = next(known) ~= nil
	for _, unit in ipairs({ "mouseover", "target" }) do
		if UnitExists(unit) and UnitIsDead(unit) then
			local guid = UnitGUID and UnitGUID(unit)
			if guid and isSecret(guid) then guid = nil end
			if next(sources) == nil or guid == nil or sources[guid] then
				for _, text in ipairs(C.GetUnitTooltipLines(unit)) do
					for _, g in ipairs(GATHER_LINES) do
						if not isSecret(text) and text:find(g[1], 1, true) and (not knowsAny or known[g[2]]) then
							return true
						end
					end
				end
			end
		end
	end
	return false
end

-- What's still on the corpse that needs a bag slot (not money or currency).
function BagSaver.LootNeedingRoom()
	local items = {}
	if not GetNumLootItems then return items end
	for i = 1, GetNumLootItems() do
		local slotType = GetLootSlotType and GetLootSlotType(i)
		local link = GetLootSlotLink and GetLootSlotLink(i)
		if link and (slotType == nil or slotType == 1 or slotType == (Enum and Enum.LootSlotType and Enum.LootSlotType.Item)) then
			local _, name, quantity, _, quality, _, isQuestItem = GetLootSlotInfo(i)
			local id = tonumber(link:match("item:(%d+)"))
			local iname, _, iquality, _, _, _, _, _, _, _, value, classID, subClassID = C.GetItemInfo(link)
			table.insert(items, {
				id = id, link = link, name = name or iname, count = quantity or 1,
				quality = quality or iquality or 1, value = value, classID = classID, subClassID = subClassID,
				isQuestItem = isQuestItem, lootSlot = i,
			})
		end
	end
	return items
end

function BagSaver.LootItemWorth(item)
	if item.isQuestItem or BagSaver.ItemIsNeededForQuest(item) then return math.huge end
	if item.value == nil then return nil end -- not loaded yet
	local worth = BagSaver.GetStackWorth(item)
	return worth
end

--[[ Trades: clicking Trade is the key press WoW needs to delete something,
	so if what the other player is giving you needs more bag slots than you
	have free (counting the slots your own items leave), BagSaver trashes
	that many of your cheapest gray/white stacks, each worth less than the
	best thing you're getting, right then. Same safety rules as loot trades:
	never greens or better, never anything protected. If it can't free
	enough room that way, it trashes nothing and says so. Option
	lootWorthCheck (/bs lootcheck) covers this too. --]]
function BagSaver.MakeRoomForTrade()
	if BagSaver.GetConfigValue("lootWorthCheck") == false then return 0 end
	if not GetTradeTargetItemInfo then return 0 end
	local slots = MAX_TRADABLE_ITEMS or 6
	local incoming, outgoing, best = 0, 0, 0
	for i = 1, slots do
		local name, _, quantity, quality = GetTradeTargetItemInfo(i)
		if name then
			incoming = incoming + 1
			local link = GetTradeTargetItemLink and GetTradeTargetItemLink(i)
			local id = link and tonumber(link:match("item:(%d+)"))
			local w = 0
			if id then
				local _, _, iq, _, _, _, _, _, _, _, value, classID, subClassID = C.GetItemInfo(link)
				local it = { id = id, link = link, name = name, count = quantity or 1, quality = quality or iq or 1,
					value = value, classID = classID, subClassID = subClassID }
				w = BagSaver.GetStackWorth(it) or 0
				if (it.quality or 1) >= 2 or (w == 0) then w = math.huge end -- greens, or unpriced: worth taking
			else
				w = math.huge
			end
			if w > best then best = w end
		end
		if GetTradePlayerItemInfo and GetTradePlayerItemInfo(i) then outgoing = outgoing + 1 end
	end
	local need = incoming - BagSaver.GetNumFreeBagSlots() - outgoing
	if need <= 0 then return 0 end
	local victims = {}
	for _, item in ipairs(BagSaver.FindLeastValuableStacks(need + 10)) do
		if #victims >= need then break end
		if (item.quality or 0) <= 1 and not BagSaver.ItemIsNeededForQuest(item) and (item.worth or 0) < best then
			victims[#victims + 1] = item
		end
	end
	if #victims < need then
		print("BagSaver: this trade needs " .. need .. " more bag slot" .. (need > 1 and "s" or "")
			.. " and there isn't enough cheap junk to make room - free some up, then click Trade again.")
		return 0
	end
	local done = 0
	for _, v in ipairs(victims) do
		v.forLoot = best
		if BagSaver.TrashItem(v) then done = done + 1 end
	end
	return done
end

-- The cheapest stack you'd give up for loot (gray or white, not protected).
function BagSaver.LootTradeCandidate()
	for _, item in ipairs(BagSaver.FindLeastValuableStacks(10)) do
		if (item.quality or 0) <= 1 and not BagSaver.ItemIsNeededForQuest(item) then
			return item
		end
	end
	return nil
end

local function noteOnce(msg)
	if BagSaver.lootSkipNoted then return end
	BagSaver.lootSkipNoted = true
	print("BagSaver: " .. msg)
end

-- After the trade, pick up the loot it was for.
function BagSaver.LootPendingSoon()
	local p = BagSaver.pendingLoot
	if not p or not lootOpen then return end
	C_Timer.After(0.3, function()
		if lootOpen and GetLootSlotLink and GetLootSlotLink(p.slot) == p.link and LootSlot then
			LootSlot(p.slot)
		end
		BagSaver.pendingLoot = nil
	end)
end

-- Returns true when it handled the full bags (traded or left the loot),
-- false to fall back to the usual handling.
function BagSaver.MakeRoomForLoot()
	if BagSaver.GetConfigValue("lootWorthCheck") == false or not lootOpen then return false end
	local items = BagSaver.LootNeedingRoom()
	if #items == 0 or BagSaver.LootSourceGatherable() then return false end
	local best, bestWorth = nil, -1
	for _, item in ipairs(items) do
		local w = BagSaver.LootItemWorth(item)
		if w == nil then return false end -- can't value it yet: don't guess
		if w > bestWorth then best, bestWorth = item, w end
	end
	local victim = BagSaver.LootTradeCandidate()
	if not victim then
		noteOnce("bags full and nothing cheap enough to swap for this loot - left it.")
		return true
	end
	if bestWorth <= (victim.worth or 0) then
		noteOnce("nothing in this loot is worth more than " .. victim.link .. " ("
			.. BagSaver.GetMoneyString(victim.worth or 0) .. ") - left it.")
		return true
	end
	victim.forLoot = bestWorth
	BagSaver.pendingLoot = { slot = best.lootSlot, link = best.link }
	if BagSaver.TrashItem(victim) then
		print("BagSaver: trashed " .. victim.link .. " (" .. BagSaver.GetMoneyString(victim.worth or 0) .. ") for " .. best.link
			.. (bestWorth < math.huge and (" (" .. BagSaver.GetMoneyString(bestWorth) .. ")") or ""))
		BagSaver.LootPendingSoon()
	else
		BagSaver.SetArmedItem(victim)
	end
	return true
end

--[[ Bag scanning --]]

function BagSaver.BagSearch(addFoundItem)
	local itemsFound = {}
	for itemQuality=0,8 do
		itemsFound[itemQuality] = {}
	end
	local numItemsFound = 0
	for bag = 0,NUM_BAG_SLOTS do
		for slot = 1,(C.GetContainerNumSlots(bag) or 0) do
			local id = C.GetContainerItemID(bag,slot)
			if id then --We're not looking at an empty slot
				local currentItem = BagSaver.BuildItemTable(bag,slot,id)
				if currentItem ~= nil and itemsFound[currentItem.quality] and addFoundItem(currentItem, itemsFound) then
					numItemsFound = numItemsFound + 1
				end
			end
		end
	end
	return itemsFound, numItemsFound
end

function BagSaver.IsJunkItem(item, itemTable)
	local playerClassLocal, playerClass = UnitClass("player")
	-- Never auto-sell tradeskill tools (Skinning Knife, Mining Pick, etc.), whatever a junk plugin says
	if BagSaver.ItemIsCraftingTool(item) then
		return false
	end
	-- Never sell or trash ammo, quivers/ammo pouches or soul shards
	if BagSaverTables.ItemIsProtected(item) then
		return false
	end
	-- Never sell or trash anything saved in an equipment set
	if BagSaver.ItemIsInEquipmentSet(item) then
		return false
	end
	-- AHledger says "Auction it": keep it for the AH (unless it sells slowly
	-- slower than its category's keep setting)
	if BagSaver.AHledgerSaysAuction(item) then
		return false
	end
	if item.value > 0 and not item.hasNoValue then --We don't care about items we can't sell
		if BagSaver.GetConfigValue("autoSellBaganatorJunk") and BagSaverBaganator.IsAvailable() then
			if not BagSaver.ItemIsMiscellaneousExcluded(item) and BagSaverBaganator.IsJunk(item) then
				tinsert(itemTable[item.quality],item)
				return true
			end
		end
		if (BagSaver.GetConfigValue("autoSellGrayItems")) then
			if item.quality == 0 then
				tinsert(itemTable[item.quality],item)
				return true
			end
		end
		if BagSaver.GetConfigValue("autoSellUnusableBoundItems") then
			if item.isSoulbound then
				if BagSaver.ItemIsExcludedFromUnusableBound(item) then --Handle special cases and manual exclusions
					return false
				end
				local classTable = BagSaverTables["UnusableEquipment"][playerClass]
				if (classTable and classTable[item.classID] ~= nil and
					classTable[item.classID][item.subClassID] ~= nil) then --item is soulbound and could never be equipped by the player's class
					tinsert(itemTable[item.quality],item)
					return true
				end
			end
		end
		if BagSaver.GetConfigValue("autoSellNonPrimaryBoundArmor") then
			if item.isSoulbound then
				if BagSaver.ItemIsExcludedFromNonPrimaryBound(item) then --Handle special cases and manual exclusions
					return false
				end
				if BagSaverTables.ItemIsArmor(item) and BagSaverTables.IsNonPrimaryArmor(playerClass, item.subClassID) then --item is of an armor type below the primary type of the player's class
					tinsert(itemTable[item.quality],item)
					return true
				end
			end
		end
		if BagSaver.GetConfigValue("autoSellUselessForClass") then
			if item.isSoulbound and BagSaver.ItemIsUselessForClass(item) and not BagSaver.ItemIsExcludedFromUnusableBound(item) then
				tinsert(itemTable[item.quality],item)
				return true
			end
		end
		if BagSaver.GetConfigValue("autoSellNonUpgrades") ~= false and BagSaver.IsUnneededGear(item) then
			tinsert(itemTable[item.quality],item)
			return true
		end
		if BagSaver.SellsByVerdict(item) then
			tinsert(itemTable[item.quality],item)
			return true
		end
		if BagSaver.IsSlowSeller(item) then
			tinsert(itemTable[item.quality],item)
			return true
		end
		if BagSaver.GetConfigValue("autoSellNeverAuction") and BagSaver.IsNeverWorthAuctioning(item) then
			tinsert(itemTable[item.quality],item)
			return true
		end
	end
	return false
end

--[[ AHledger's verdict, the same rule its tooltip uses:
	"Auction it" when the median is at least 1.5x the vendor price, and its
	sales pace from units listed over units sold a day: fast under 1 day,
	steadily up to 3, slowly up to 14, barely beyond (sold out: fast if one
	or more sell a day). Returns verdict ("auction" | "vendor" | "either"),
	pace ("fast" | "steady" | "slow" | "barely"), or nil without AHledger. --]]
BagSaver.AH_OVER_VENDOR = 1.5
function BagSaver.AHledgerVerdict(itemID, vendorEach)
	local api = AHledgerAPI
	if not (api and api.GetPrice and itemID) then return nil end
	local ok, p = pcall(api.GetPrice, itemID)
	if not ok or type(p) ~= "table" then return nil end
	local median = tonumber(p.median)
	local vendor = tonumber(vendorEach)
	if vendor and vendor <= 0 then vendor = nil end
	local verdict
	if median and (not vendor or median >= vendor * BagSaver.AH_OVER_VENDOR) then verdict = "auction"
	elseif vendor and (not median or median < vendor) then verdict = "vendor"
	elseif median then verdict = "either" end
	local pace
	local perDay, qty = tonumber(p.soldPerDay), tonumber(p.quantity) or 0
	if perDay then
		if qty <= 0 then
			pace = perDay >= 1 and "fast" or "barely"
		else
			local days = perDay > 0 and qty / perDay or nil
			if not days or days > 14 then pace = "barely"
			elseif days < 1 then pace = "fast"
			elseif days <= 3 then pace = "steady"
			else pace = "slow" end
		end
	end
	return verdict, pace
end

-- Keep out of auto-sell (and trash): AHledger says "Auction it". Only items it
-- says "Vendor it" or "Auction or vendor" (or has no price for) get sold.
-- Soulbound items can't be auctioned, so they're not kept by this.
-- Option keepAHledgerAuction (on by default).
function BagSaver.AHledgerSaysAuction(item)
	if BagSaver.GetConfigValue("keepAHledgerAuction") == false then return false end
	if not item or not item.id or item.isSoulbound or item.isBound then return false end
	if BagSaver.IsGenuineJunk(item) then return false end
	local verdict = BagSaver.AHledgerVerdict(item.id, item.value)
	return verdict == "auction" and not BagSaver.IsSlowSeller(item)
end

--[[ Health and mana sources: never sold or trashed (option keepHealthMana, on
	by default). A consumable whose "Use:" line restores or heals health or
	mana: food, drink, healing and mana potions, bandages, healthstones, mana
	gems. Read from the tooltip when FairPrice can supply it; otherwise all
	food & drink and bandages, and potions whose spell heals or restores mana. --]]
local function restoresHealthOrMana(line)
	local l = line:lower()
	if not l:find("^use:") then return false end
	if not (l:find("restore") or l:find("heal") or l:find("regenerat")) then return false end
	return l:find("health") or l:find("mana") or l:find("damage") or l:find("life")
end
BagSaver.RestoresHealthOrMana = restoresHealthOrMana

--[[ Outclassed food, drink and potions: required level 15 or more below
	yours (option outclassedLevels, 0 = keep them all). Food and drink come
	in tiers every 10 levels (1, 5, 15, 25, 35, 45, 55) and potions in similar
	steps, so this keeps your current tier and the one below as backup and
	lets older ones be sold like anything else. At level 25: level 15 food
	and Healing Potions (12) are kept; level 1-5 food and Minor/Lesser
	potions aren't. Bandages are always kept (they go by First Aid, not
	level). --]]
function BagSaver.IsOutclassedConsumable(item)
	local gap = tonumber(BagSaver.GetConfigValue("outclassedLevels")) or 15
	if gap <= 0 or not item or not item.id or item.classID ~= 0 then return false end
	if item.subClassID == 7 then return false end -- bandages
	local name = item.name or ""
	if name:find("Bandage") then return false end
	local get = C.GetItemInfo or (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not get then return false end
	local minLevel = select(5, get(item.id))
	if not minLevel or minLevel <= 0 then return false end
	local level = UnitLevel and UnitLevel("player") or 0
	return minLevel <= level - gap
end

function BagSaver.IsHealthOrManaSource(item)
	if not item or item.classID ~= 0 then return false end
	if BagSaver.GetConfigValue("keepHealthMana") == false then return false end
	if BagSaver.IsOutclassedConsumable(item) then return false end
	local G = FairPrice and FairPrice.Gear
	local lines = G and G.TooltipLines and item.id and G.TooltipLines(item.id)
	if lines and #lines > 0 then
		for _, line in ipairs(lines) do
			if restoresHealthOrMana(line) then return true end
		end
		return false
	end
	if item.subClassID == 5 or item.subClassID == 7 then return true end -- food & drink, bandages
	if item.subClassID == 1 and item.id then -- potions
		local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
		local spell = getSpell and getSpell(item.id)
		if spell and (spell:find("Heal") or spell:find("Mana") or spell:find("Rejuvenat") or spell:find("Restore")) then
			return true
		end
	end
	return false
end

--[[ Food, potions and pet food: never sold or trashed, whatever their level,
	price or sales pace. Options keepFood, keepPotions and keepPetFood (all on
	by default). With one off, those items go by the other rules again. --]]

-- Questie's list of everything a pet can eat, by food type, and the names the
-- game gives those types. nil without Questie.
local petFoodData
local function questiePetFood()
	if petFoodData then return petFoodData end
	local loader = rawget(_G, "QuestieLoader")
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
	local ok, data = pcall(function() return loader:ImportModule("LibQuestieDB").Support.Get("PetFood") end)
	if not ok or type(data) ~= "table" or type(data.itemIdsByFoodType) ~= "table" or type(data.foodTypesByName) ~= "table" then
		return nil
	end
	local types = {}
	for foodType, ids in pairs(data.itemIdsByFoodType) do
		for _, id in ipairs(ids) do types[id] = foodType end
	end
	petFoodData = { types = types, names = data.foodTypesByName }
	return petFoodData
end

function BagSaver.IsFood(item)
	if not item or item.classID ~= 0 then return false end
	if item.subClassID == 5 then return true end -- food & drink
	local data = questiePetFood()
	if data and data.types[item.id] then return true end
	local G = FairPrice and FairPrice.Gear
	for _, line in ipairs((G and G.TooltipLines and item.id and G.TooltipLines(item.id)) or {}) do
		if type(line) == "string" and line:lower():find("remain seated") then return true end
	end
	return false
end

-- Potions, elixirs and flasks.
function BagSaver.IsPotion(item)
	if not item or item.classID ~= 0 then return false end
	local sub, name = item.subClassID, item.name or ""
	return sub == 1 or sub == 2 or sub == 3
		or name:find("Potion") ~= nil or name:find("Elixir") ~= nil or name:find("^Flask of") ~= nil
end

-- Asks the game what the pet that's out eats and saves it for this character,
-- so it's still known while the pet is dismissed (mounted, or stabled).
function BagSaver.UpdatePetDiet()
	if select(2, UnitClass("player")) ~= "HUNTER" then return end
	local data = questiePetFood()
	if not data or not HasPetUI or not select(2, HasPetUI()) then return end
	local names
	if C_PetInfo and C_PetInfo.GetPetFoodTypes then names = C_PetInfo.GetPetFoodTypes()
	elseif GetPetFoodTypes then names = { GetPetFoodTypes() } end
	local diet, any = { types = {} }, false
	for _, name in ipairs(type(names) == "table" and names or {}) do
		local foodType = not isSecret(name) and data.names[name]
		if foodType then diet.types[foodType] = true; any = true end
	end
	if not any then return end -- not loaded yet: keep what we knew
	local level = UnitLevel("pet")
	diet.level = not isSecret(level) and tonumber(level) or 0
	BagSaver.SetConfigValue("petDiet", diet)
end

-- Food your pet eats, cooked or raw. A pet refuses food whose item level is 30
-- or more below its own level. Until BagSaver has seen a hunter's pet, all pet
-- food is kept.
BagSaver.PET_REFUSES_BELOW = 30
function BagSaver.IsPetFood(item)
	if not item or not item.id or select(2, UnitClass("player")) ~= "HUNTER" then return false end
	local data = questiePetFood()
	local foodType = data and data.types[item.id]
	if not foodType then return false end
	BagSaver.UpdatePetDiet()
	local diet = BagSaver.GetConfigValue("petDiet")
	if type(diet) ~= "table" or type(diet.types) ~= "table" then return true end
	if not diet.types[foodType] then return false end
	local get = C.GetItemInfo or GetItemInfo
	local itemLevel = get and select(4, get(item.id))
	return not itemLevel or itemLevel + BagSaver.PET_REFUSES_BELOW > (diet.level or 0)
end

function BagSaver.IsKeptFoodOrPotion(item)
	return (BagSaver.GetConfigValue("keepFood") ~= false and BagSaver.IsFood(item))
		or (BagSaver.GetConfigValue("keepPotions") ~= false and BagSaver.IsPotion(item))
		or (BagSaver.GetConfigValue("keepPetFood") ~= false and BagSaver.IsPetFood(item))
end

--[[ Gray items are junk whatever AHledger says. No recipe in the game uses a
	gray item as a reagent (all 1,453 gray items checked against every recipe's
	reagents, 740 items), so a gray item's only use is the vendor. AHledger
	still says "Auction it" for most of them (206 of the 275 gray items priced
	on RP PvP Alliance US) because people list them far above vendor price,
	and listings that expire or get cancelled look like sales to it.
	Never quest items, and never an item whose tooltip says it's a crafting
	reagent (in case Forever adds a recipe that uses one).
	Option grayIgnoresAHledger (on by default). --]]
local REAGENT_TEXT = { ["Crafting Reagent"] = true, ["Reagent"] = true }
if PROFESSIONS_USED_IN_COOKING then REAGENT_TEXT[PROFESSIONS_USED_IN_COOKING] = true end
function BagSaver.IsGenuineJunk(item)
	if BagSaver.GetConfigValue("grayIgnoresAHledger") == false then return false end
	if not item or item.quality ~= 0 or item.classID == 12 then return false end
	local G = FairPrice and FairPrice.Gear
	if G and G.TooltipLines and item.id then
		for _, line in ipairs(G.TooltipLines(item.id) or {}) do
			if REAGENT_TEXT[line] then return false end
		end
	end
	return true
end

--[[ AHledger's verdict comes first. "Vendor it" (a vendor pays more than the
	auction house) and "Either" (the vendor pays about the median) are sold to
	the vendor whatever the sales pace; the pace settings below only decide
	about "Auction it" items. Option sellVendorOrEither (on by default).
	Not: gear (the upgrade rule decides), quest items, bags, rare or better,
	your keep list, or, with Keep Reagents on, reagents for a profession you
	know (Cured Medium Hide
	for leatherworking, Crisp Spider Meat for cooking...) or recipes for one. --]]
local RECIPE_PROFESSION = { [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing",
	[5] = "Cooking", [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing" }

-- Professions with recipes, in the order the profession window lists them.
BagSaver.CRAFTS = { "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring",
	"Cooking", "First Aid", "Fishing" }
-- You can only have two of these. true = has recipes, false = gathering.
local PRIMARY = { Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true, Leatherworking = true,
	Tailoring = true, Herbalism = false, Mining = false, Skinning = false }

-- What the game says right now: your skills, whether a collapsed section of
-- the skill window hides some, and whether it could be read at all.
local function readSkills()
	local known, collapsed = {}, false
	if GetProfessions and GetProfessionInfo then
		for _, index in pairs({ GetProfessions() }) do
			local name, _, rank = GetProfessionInfo(index)
			if name then known[name] = rank or 0 end
		end
	end
	if GetNumSkillLines and GetSkillLineInfo then
		for i = 1, GetNumSkillLines() do
			local name, isHeader, isExpanded, rank = GetSkillLineInfo(i)
			if isHeader then
				if not isExpanded then collapsed = true end
			elseif name then
				known[name] = math.max(known[name] or 0, rank or 0)
			end
		end
	end
	return known, collapsed, next(known) ~= nil
end

-- Your professions: {Leatherworking = 25, Cooking = 1, ...}. While part of the
-- skill window is collapsed, the ones seen last time count too.
function BagSaver.KnownProfessions()
	local known, collapsed, readable = readSkills()
	if collapsed or not readable then
		for name, rank in pairs(BagSaver.GetConfigValue("seenProfessions") or {}) do
			known[name] = known[name] or rank
		end
	end
	return known
end

-- Remembers your professions, and takes a planned one off the plan once you
-- have learned it. Returns false if the game hasn't sent your skills yet.
function BagSaver.RefreshProfessions()
	local _, _, readable = readSkills()
	if not readable then return false end
	local known, seen = BagSaver.KnownProfessions(), {}
	for name in pairs(PRIMARY) do seen[name] = known[name] end
	for _, name in ipairs(BagSaver.CRAFTS) do seen[name] = known[name] end
	BagSaver.SetConfigValue("seenProfessions", seen)
	local planned = BagSaver.GetConfigValue("plannedProfessions")
	if type(planned) == "table" then
		local left = {}
		for name in pairs(planned) do
			if not known[name] then left[name] = true end
		end
		BagSaver.SetPlannedProfessions(left)
	end
	return true
end

function BagSaver.SetPlannedProfessions(planned)
	BagSaver.SetConfigValue("plannedProfessions", next(planned) and planned or nil)
end

-- Both main professions chosen, at least one with recipes: nothing to ask.
-- Two gathering ones (Herbalism and Mining) may still make way for a craft.
function BagSaver.ProfessionsSettled()
	local count, crafts = 0, 0
	local known = BagSaver.KnownProfessions()
	for name, hasRecipes in pairs(PRIMARY) do
		if known[name] then
			count = count + 1
			if hasRecipes then crafts = crafts + 1 end
		end
	end
	return count >= 2 and crafts >= 1
end

--[[ The game tells addons which professions you have, but not which ones you
	mean to learn, so BagSaver asks for those once per character - and not at
	all if your professions are settled. Closing the window without clicking
	Done asks again next login. --]]
function BagSaver.CheckProfessions(try)
	try = try or 1
	local readable = BagSaver.RefreshProfessions()
	if BagSaver.GetConfigValue("professionsAsked") then return end
	if (not readable and try < 6) or (InCombatLockdown and InCombatLockdown()) then
		C_Timer.After(10, function() BagSaver.CheckProfessions(try + 1) end)
		return
	end
	if BagSaver.ProfessionsSettled() then return end
	BagSaverUI.ShowProfessionWindow()
end

-- For a profession you know: a reagent its recipes use, or a recipe for it.
function BagSaver.UsefulForYourProfessions(item)
	local known = BagSaver.KnownProfessions()
	local planned = BagSaver.GetConfigValue("plannedProfessions")
	if type(planned) == "table" and next(planned) then
		local both = {}
		for k, v in pairs(known) do both[k] = v end
		for k in pairs(planned) do both[k] = both[k] or 0 end
		known = both
	end
	if item.classID == 9 then
		local prof = RECIPE_PROFESSION[item.subClassID]
		return prof == nil or known[prof] ~= nil -- class books and unknown kinds: kept
	end
	local list = BagSaverTables.ProfessionReagents and BagSaverTables.ProfessionReagents[item.id]
	if list then
		for prof in list:gmatch("[^,]+") do
			if known[prof] then return true end
		end
	end
	return false
end

-- The setting that covers it: keepRecipes (on by default) or keepReagents
-- (off by default: reagents then go by the same rules as anything else).
function BagSaver.KeepsForProfessions(item)
	local key = item.classID == 9 and "keepRecipes" or "keepReagents"
	return BagSaver.GetConfigValue(key) == true and BagSaver.UsefulForYourProfessions(item)
end

--[[ Recipes for professions you know, and their reagents if you turn that on,
	are never sold or trashed by any rule - a recipe you can't learn yet
	included. A recipe whose tooltip says you already know it
	is fair game. Grays are never reagents, so they're not covered. --]]
local ALREADY_KNOWN = ITEM_SPELL_KNOWN or "Already known"
function BagSaver.ProfessionProtected(item)
	if not item or not item.id or (item.quality or 0) == 0 then return false end
	if not BagSaver.KeepsForProfessions(item) then return false end
	if item.classID == 9 then
		local G = FairPrice and FairPrice.Gear
		for _, line in ipairs((G and G.TooltipLines and G.TooltipLines(item.id)) or {}) do
			if line == ALREADY_KNOWN then return false end
		end
	end
	return true
end

function BagSaver.SellsByVerdict(item)
	if BagSaver.GetConfigValue("sellVendorOrEither") == false then return false end
	if not item or not item.id or (item.value or 0) <= 0 then return false end
	if (item.quality or 0) > 2 then return false end
	if item.classID == 2 or item.classID == 4 or item.classID == 12 or item.classID == 1 then return false end
	local keep = BagSaver.GetConfigValue("keepItems")
	if type(keep) == "table" and keep[item.id] then return false end
	local verdict = BagSaver.AHledgerVerdict(item.id, item.value)
	if verdict ~= "vendor" and verdict ~= "either" then return false end
	if BagSaverTables.IsClassReagent(item) then return false end
	if BagSaver.KeepsForProfessions(item) then return false end
	return true
end

--[[ Keep by sales pace, per category (Settings > BagSaver > Keep by Sales Pace).
	Items AHledger says to auction (or "Auction or vendor") are kept for the
	auction house if they sell at least as fast as the category's setting,
	using AHledger's own paces; slower ones are auto-sold to the vendor
	(defaults: the typical pace for the category, see OBSERVED_PACE):
	  barely  "Barely sells" or faster: keep everything
	  slow    "Sells slowly" or faster
	  steady  "Sells steadily" or faster
	  fast    "Sells fast" only
	Never sells soulbound items (other rules cover those), rare or better,
	kept items (/bs keep), items AHledger has no sales pace for, or gear that
	FairPrice doesn't say is not an upgrade. --]]
BagSaver.SLOW_CLASSES = {
	{ 4, "Armor" },
	{ 2, "Weapons" },
	{ 7, "Trade Goods", "cloth, leather, herbs, ore, meat, elemental..." },
	{ 0, "Consumables", "food, potions, scrolls, bandages..." },
	{ 5, "Reagents" },
	{ 9, "Recipes" },
	{ 1, "Bags" },
	{ 3, "Gems" },
	{ 15, "Miscellaneous" },
}
BagSaver.KEEP_OPTIONS = {
	{ "barely", "Barely sells" },
	{ "slow", "Sells slowly" },
	{ "steady", "Sells steadily" },
	{ "fast", "Sells fast" },
}
-- Defaults: the typical pace for each category on forever/rppvp/alliance/us,
-- from AHledger's table of 2026-11-14: the pace half the category's items sell
-- at or faster, among common/uncommon items AHledger says to auction (or
-- "Auction or vendor"). So by default an item that sells slower than is
-- typical for its category is vendored.
--   Armor 1769 items: 30% fast, 45% steady, 14% slow, 11% barely -> steady
--   Weapons 317: 27/49/15/9 -> steady      Trade Goods 316: 34/35/23/8 -> steady
--   Recipes 272: 22/52/19/7 -> steady      Consumables 262: 16/41/34/9 -> steady
--   Miscellaneous 150: 8/27/34/31 -> slow  Bags 33: 42/39/15/3 -> steady
--   Gems 19: 26/37/32/5 -> steady          Reagents: 1 item, too few -> keep all
BagSaver.OBSERVED_PACE = { [4] = "steady", [2] = "steady", [7] = "steady", [0] = "steady",
	[5] = "barely", [9] = "steady", [1] = "steady", [3] = "steady", [15] = "slow" }
BagSaver.PACE_RANK = { barely = 1, slow = 2, steady = 3, fast = 4 }
BagSaver.KEEP_MIN = BagSaver.PACE_RANK

-- The category's setting. Older settings carry over: "always" was keep
-- everything (now "barely"), and the first version's on/off box sold slow
-- and barely-selling items (now "steady").
function BagSaver.SlowKeepSetting(classID)
	if classID == nil then return "barely" end
	local v = BagSaver.GetConfigValue("slowKeep" .. classID)
	if v == nil and DefaultConfig then v = DefaultConfig["slowKeep" .. classID] end
	if v == "always" then v = "barely" end
	if (v == nil or v == "barely") and BagSaver.GetConfigValue("slowSell" .. classID) == true then v = "steady" end
	return BagSaver.KEEP_MIN[v or ""] and v or "barely"
end

function BagSaver.DefaultSlowKeep(classID)
	return DefaultConfig["slowKeep" .. classID] or "barely"
end

function BagSaver.SetSlowKeep(classID, value)
	BagSaver.SetConfigValue("slowKeep" .. classID, value)
	BagSaver.SetConfigValue("slowSell" .. classID, false)
end

-- Sold for its pace: slower than its category's keep setting.
function BagSaver.PaceTooSlow(classID, pace)
	local rank = BagSaver.PACE_RANK[pace or ""]
	if not rank then return false end
	return rank < BagSaver.KEEP_MIN[BagSaver.SlowKeepSetting(classID)]
end

function BagSaver.IsSlowSeller(item)
	if not item or not item.id or item.isSoulbound or item.isBound then return false end
	if (item.quality or 0) > 2 or BagSaver.SlowKeepSetting(item.classID) == "barely" then return false end
	local keep = BagSaver.GetConfigValue("keepItems")
	if type(keep) == "table" and keep[item.id] then return false end
	local verdict, pace = BagSaver.AHledgerVerdict(item.id, item.value)
	if verdict ~= "auction" and verdict ~= "either" then return false end
	if not BagSaver.PaceTooSlow(item.classID, pace) then return false end
	if BagSaver.SlowButWorthIt(item) then return false end -- slow, but worth the wait
	if item.classID == 2 or item.classID == 4 then
		local G = FairPrice and FairPrice.Gear
		if not (G and G.IsUpgradeLink) then return false end
		local ok, upgrade = pcall(G.IsUpgradeLink, item.link, item.id)
		if not ok or upgrade ~= false then return false end
	end
	return true
end

-- Gear that isn't an upgrade for you and that AHledger says to vendor (or
-- "Auction or vendor"): FairPrice scores it with your stat priority against
-- what you wear, including weapons and armor you're not trained in and gear
-- above its level range. Soulbound gear can't be auctioned, so only the
-- upgrade test applies to it. Never rare or better, never gear FairPrice
-- can't score (stats not loaded, shirts, tabards), never kept items.
-- Option autoSellNonUpgrades (on by default); needs FairPrice.
function BagSaver.IsUnneededGear(item)
	if not item or not item.id or (item.classID ~= 2 and item.classID ~= 4) then return false end
	if (item.quality or 0) > 2 then return false end
	local keep = BagSaver.GetConfigValue("keepItems")
	if keep and keep[item.id] then return false end
	local G = FairPrice and FairPrice.Gear
	if not (G and G.IsUpgradeLink) then return false end
	local ok, upgrade = pcall(G.IsUpgradeLink, item.link, item.id)
	if not ok or upgrade ~= false then return false end
	if item.isSoulbound or item.isBound then return true end
	local verdict = BagSaver.AHledgerVerdict(item.id, item.value)
	return verdict == "vendor" or verdict == "either"
end

-- Materials that can never earn more on the AH than at a vendor: listed at 1c
-- under the lowest price Auctionator has seen, no stack size beats the vendor
-- after the 5% cut and the deposit (the tooltip's "Auction (never)").
-- Only gray/white trade goods, reagents, gems and miscellaneous items with an
-- Auctionator price; never gear, consumables, bags, recipes or quest items,
-- and never anything on the keep list (/bs keep).
local NEVER_CLASSES = { [3] = true, [5] = true, [7] = true, [15] = true }

function BagSaver.IsNeverWorthAuctioning(item)
	if not item or item.isSoulbound or (item.quality or 0) > 1 then return false end
	if not NEVER_CLASSES[item.classID] then return false end
	if item.hasNoValue or (item.value or 0) <= 0 then return false end
	local keep = BagSaver.GetConfigValue("keepItems")
	if type(keep) == "table" and item.id and keep[item.id] then return false end
	local unit = BagSaver.GetAuctionUnitPrice(item)
	if not unit then return false end -- no AH price yet: don't guess
	if not (BagSaverTooltip and BagSaverTooltip.MinProfitableStack) then return false end
	return BagSaverTooltip.MinProfitableStack(unit, item.value) == nil
end

function BagSaver.ItemIsExcludedFromUnusableBound(item)
	if BagSaver.ItemIsMiscellaneousExcluded(item) then --Miscellaneous items that should not be auto-sold
		return true
	end
	if BagSaver.ItemRequiresEngineering(item) then --Soulbound items that require engineering should not be sold
		return true
	end
	if BagSaver.ItemRequiresFishing(item) then --Soulbound items that require fishing should not be sold
		return true
	end
	if BagSaverTables["FishingTools"][item.id] then --Fishing Items that do not "require fishing"
		return true
	end
	return false
end

function BagSaver.ItemIsExcludedFromNonPrimaryBound(item)
	if item.equipSlot == "INVTYPE_CLOAK" then --Cloaks are all considered to be cloth, so they would be considered non-prmary for most classes
		return true
	end
	return BagSaver.ItemIsExcludedFromUnusableBound(item)
end

function BagSaver.IsItemExcludedFromDisposal(item)
	if BagSaver.ItemIsMiscellaneousExcluded(item) then
		return true
	end
	if BagSaver.GetConfigValue("exemptCraftingToolsFromDiscard") and BagSaver.ItemIsCraftingTool(item) then
		return true
	end
	if BagSaver.GetConfigValue("exemptFishingToolsFromDiscard") and BagSaver.ItemIsFishingTool(item) then
		return true
	end
	return false
end

function BagSaver.BuildItemTable(bag,slot,id)
	local containerItemInfo = C.GetContainerItemInfo(bag,slot)
	if not containerItemInfo then
		return nil
	end
	local name, _link, quality, iLevel, reqLevel, class, subClass, maxStack, equipSlot, iconID, value, classID, subClassID = C.GetItemInfo(id)

	if value == nil then
		return nil -- item info not cached yet
	end

	local itemTable = {}
	itemTable.id = id
	itemTable.bag = bag
	itemTable.slot = slot
	itemTable.value = value
	itemTable.count = containerItemInfo.stackCount or 1
	itemTable.name = name
	itemTable.link = containerItemInfo.hyperlink
	itemTable.quality = containerItemInfo.quality or quality or 1
	itemTable.classID = classID
	itemTable.subClassID = subClassID
	itemTable.equipSlot = equipSlot
	itemTable.texture = containerItemInfo.iconFileID or iconID
	itemTable.hasNoValue = containerItemInfo.hasNoValue
	itemTable.isSoulbound = BagSaver.ItemIsSoulbound(itemTable, containerItemInfo)

	return itemTable
end

-- Tooltip lines are only fetched when a rule actually needs them, then cached on the item
local function GetTooltipLines(item)
	if not item.tooltipLines then
		item.tooltipLines = C.GetBagItemTooltipLines(item.bag, item.slot)
	end
	return item.tooltipLines
end

function BagSaver.ItemIsSoulbound(item, containerItemInfo)
	-- Only equipment matters for the soulbound rules; skip the tooltip scan for everything else
	if item.classID ~= C.ItemClass.Weapon and item.classID ~= C.ItemClass.Armor then
		return false
	end
	if containerItemInfo and containerItemInfo.isBound == false then
		return false
	end
	-- isBound is also true for account-bound items, so confirm "Soulbound" in the tooltip
	for _, text in ipairs(GetTooltipLines(item)) do
		if text == ITEM_SOULBOUND then
			return true
		end
	end
	return false
end

-- UNIT_SKINNABLE_BOLTS contains the localized string "Requires Engineering".
-- Break it into words so we can match variants, e.g. "Requires Pandaria Engineering"
local bs_eng_words = {}
for word in (UNIT_SKINNABLE_BOLTS or "Requires Engineering"):gmatch("%S+") do table.insert(bs_eng_words, word) end

local fishingName = PROFESSIONS_FISHING
if not fishingName then
	if C_Spell and C_Spell.GetSpellName then
		fishingName = C_Spell.GetSpellName(7620)
	elseif GetSpellInfo then
		fishingName = GetSpellInfo(7620)
	end
end
fishingName = fishingName or "Fishing"
local requiresWord = ENCHANT_CONDITION_REQUIRES or bs_eng_words[1] or "Requires"

function BagSaver.ItemRequiresEngineering(item)
	if not bs_eng_words[1] or not bs_eng_words[#bs_eng_words] then return false end
	for _, text in ipairs(GetTooltipLines(item)) do
		if text:find(bs_eng_words[1], 1, true) and text:find(bs_eng_words[#bs_eng_words], 1, true) then
			return true
		end
	end
	return false
end

function BagSaver.ItemRequiresFishing(item)
	for _, text in ipairs(GetTooltipLines(item)) do
		if text:find(requiresWord, 1, true) and text:find(fishingName, 1, true) then
			return true
		end
	end
	return false
end

function BagSaver.ItemIsMiscellaneousExcluded(item)
	return BagSaverTables["Miscellaneous"][item.id] ~= nil
end

function BagSaver.ItemIsCraftingTool(item)
	return BagSaverTables["CraftingTools"][item.id] ~= nil
end

function BagSaver.ItemIsFishingTool(item)
	return BagSaverTables["FishingTools"][item.id] ~= nil
end

function BagSaver.ItemIsUselessForClass(item)
	-- WoW Forever uses Classic Era rules: Hunters fight in melee (Raptor Strike,
	-- dual wield) and Warriors/Rogues use bows/guns, so nothing a class can
	-- equip is "useless". Truly unequippable gear is covered by the unusable rule.
	if C.IsForever then
		return false
	end
	local playerClassLocal, playerClass = UnitClass("player")
	if playerClass == "HUNTER" then
		-- In MoP the bow/gun/crossbow is the Hunter's main-hand weapon; melee weapons do nothing
		return BagSaverTables.ItemIsMeleeWeapon(item)
	else
		-- Only Hunters can use bows/guns/crossbows in MoP
		return BagSaverTables.ItemIsRangedWeapon(item)
	end
end

function BagSaver.GetNumFreeBagSlots()
	local totalFreeSlots = 0
	for bag = 0,NUM_BAG_SLOTS do
		local freeSlots, bagType = C.GetContainerNumFreeSlots(bag)
		if bagType == 0 then
			totalFreeSlots = totalFreeSlots + (freeSlots or 0)
		end
	end
	return totalFreeSlots
end

function BagSaver.IsDisposableItemFrameShown()
	for i,frame in pairs(BagSaverUI["DisposableItemFrames"]) do
		if frame:IsShown() then
			return true
		end
	end

	return false
end

--[[ Slash commands --]]

function BagSaver.SlashCmdHandler(msg, editbox)
	msg = string.lower(msg or "")
	if (msg == "config" or msg == "options") then
		C.OpenSettings("BagSaver")
	elseif (msg == "dumpconfig") then
		print("With defaults")
		for k,v in pairs(DefaultConfig) do
			print(k,BagSaver.GetConfigValue(k))
		end
		print("Direct table")
		for k,v in pairs(BagSaverConfig) do
			print(k,v)
		end
	elseif (msg == "dumpequip") then
		BagSaverTables.DumpEquipmentTable()
	elseif (msg == "dumparmor") then
		BagSaverTables.DumpNonPrimaryArmorTable()
	elseif (msg == "dumpcraft") then
		BagSaverTables.DumpCraftingToolsTable()
	elseif (msg == "dumpfish") then
		BagSaverTables.DumpFishingToolsTable()
	elseif (msg == "dumpmisc") then
		BagSaverTables.DumpMiscTable()
	elseif (msg:match("^trashmax")) then
		local arg = msg:match("^trashmax%s+(.+)$")
		if arg then
			local g, sv, c = tonumber(arg:match("(%d+)g")) or 0, tonumber(arg:match("(%d+)s")) or 0, tonumber(arg:match("(%d+)c")) or 0
			local plain = tonumber(arg)
			local copper = plain or (g * 10000 + sv * 100 + c)
			BagSaver.SetConfigValue("trashMaxWorth", copper)
		end
		print("BagSaver: never trashes green-or-better items, or stacks worth more than "
			.. BagSaver.GetMoneyString(BagSaver.TrashMaxWorth()) .. ". /bs trashmax 50c, /bs trashmax 2s ...")
	elseif (msg:match("^plan")) then
		BagSaverUI.ShowProfessionWindow()
	elseif (msg:match("^foodtier")) then
		local n = tonumber(msg:match("^foodtier%s+(%d+)"))
		if n then BagSaver.SetConfigValue("outclassedLevels", n) end
		local gap = tonumber(BagSaver.GetConfigValue("outclassedLevels")) or 15
		print(gap == 0 and "BagSaver: all food, drink and potions are kept (/bs foodtier 15 to let outclassed ones go)"
			or ("BagSaver: food, drink and potions needing level " .. math.max(0, (UnitLevel("player") or 0) - gap)
				.. " or lower are outclassed and sold like anything else; newer ones and bandages are kept. /bs foodtier <levels> (0 = keep all)"))
		if BagSaver.GetConfigValue("keepFood") ~= false or BagSaver.GetConfigValue("keepPotions") ~= false then
			print("BagSaver: this only matters with Keep Food and Drink or Keep Potions turned off in /bs config; while on, they keep every level.")
		end
	elseif (msg:match("^worthit")) then
		local arg = msg:match("^worthit%s+(.+)$") or ""
		local function money(a)
			local g, sv, c = tonumber(a:match("(%d+)g")) or 0, tonumber(a:match("(%d+)s")) or 0, tonumber(a:match("(%d+)c")) or 0
			return tonumber(a) or (g * 10000 + sv * 100 + c)
		end
		if arg == "on" or arg == "off" then BagSaver.SetConfigValue("worthItException", arg == "on")
		elseif arg:match("^ratio%s+[%d%.]+$") then BagSaver.SetConfigValue("worthItRatio", tonumber(arg:match("[%d%.]+$")))
		elseif arg:match("^min%s+") then BagSaver.SetConfigValue("worthItMin", money(arg:match("^min%s+(.+)$")))
		elseif arg:match("^chance%s+%d+$") then BagSaver.SetConfigValue("worthItChance", tonumber(arg:match("%d+$"))) end
		print(string.format("BagSaver: slow sellers are kept for the AH anyway when they sold this week, have a %d%% chance to sell within 2 weeks of relisting, "
			.. "and the auction value is at least %sx and %s more than vendor - %s. /bs worthit on|off|ratio 3|min 50s|chance 50",
			tonumber(BagSaver.GetConfigValue("worthItChance")) or 50, tostring(BagSaver.GetConfigValue("worthItRatio") or 3),
			BagSaver.GetMoneyString(tonumber(BagSaver.GetConfigValue("worthItMin")) or 5000),
			BagSaver.GetConfigValue("worthItException") == false and "OFF" or "on"))
	elseif (msg:match("^lootcheck")) then
		local arg = msg:match("^lootcheck%s+(%a+)")
		if arg == "on" or arg == "off" then BagSaver.SetConfigValue("lootWorthCheck", arg == "on") end
		print("BagSaver: loot trades are " .. (BagSaver.GetConfigValue("lootWorthCheck") == false and "off" or "on")
			.. " - when bags fill while looting, the cheapest stack is trashed only for loot worth more; otherwise the loot is left. Clicking Trade with too little room trashes your cheapest junk for what you're getting. /bs lootcheck on|off")
	elseif (msg == "trash") then
		BagSaver.TrashLeastValuableJunk()
	elseif (msg == "quest" or msg == "quests") then
		BagSaver.InvalidateQuestNeeds()
		local needs = BagSaver.GetQuestNeeds()
		local count = 0
		print("BagSaver: items protected because a quest in your log needs them:")
		for id, q in pairs(needs.ids) do
			local name = C.GetItemInfo and C.GetItemInfo(id)
			print("  " .. tostring(name or ("item " .. id)) .. " - " .. tostring(q)); count = count + 1
		end
		for name, q in pairs(needs.names) do
			print("  " .. name .. " - " .. tostring(q)); count = count + 1
		end
		if count == 0 then print("  none") end
	elseif (msg:match("^deposit")) then
		local v = tonumber(msg:match("^deposit%s+(%d+)"))
		if v then
			BagSaver.SetConfigValue("minDeposit", v)
		end
		print("BagSaver: minimum AH deposit is " .. BagSaver.GetMoneyString(BagSaver.GetMinDeposit())
			.. " (24h deposit = 30% of the stack's vendor value, at least that). /bs deposit <copper> to change it, e.g. /bs deposit 1")
	elseif (msg:match("^keep")) then
		local arg = msg:match("^keep%s+(.+)$")
		local id = arg and (tonumber(arg) or tonumber(arg:match("item:(%d+)")))
		local keep = rawget(BagSaverConfig, "keepItems") or {}
		if id then
			keep[id] = (not keep[id]) or nil
			BagSaverConfig.keepItems = keep
			local name = C.GetItemInfo and C.GetItemInfo(id)
			print("BagSaver: " .. tostring(name or ("item " .. id)) .. (keep[id] and " will never be auto-sold as \"Auction (never)\"" or " removed from the keep list"))
		else
			local names = {}
			for k in pairs(keep) do names[#names + 1] = tostring((C.GetItemInfo and C.GetItemInfo(k)) or k) end
			print("BagSaver: /bs keep <item link or ID> toggles an item. Kept: " .. (#names > 0 and table.concat(names, ", ") or "none"))
		end
	elseif (msg == "atrtips") then
		local hide = BagSaver.GetConfigValue("hideAuctionatorTips") == false
		BagSaver.SetConfigValue("hideAuctionatorTips", hide)
		if BagSaverTooltip and BagSaverTooltip.ApplyAuctionatorTips then BagSaverTooltip.ApplyAuctionatorTips() end
		print("BagSaver: Auctionator's Vendor/Auction tooltip lines " .. (hide and "hidden" or "shown"))
	elseif (msg == "tipdebug") then
		if BagSaverTooltip and BagSaverTooltip.DebugLast then BagSaverTooltip.DebugLast() end
	elseif (msg == "tooltip") then
		local on = BagSaver.GetConfigValue("showNetTooltip") == false
		BagSaver.SetConfigValue("showNetTooltip", on)
		print("BagSaver: net auction value in tooltips " .. (on and "on" or "off"))
	elseif (msg == "value" or msg == "values") then
		BagSaver.PrintStackValues()
	elseif (msg == "next") then
		local item = BagSaver.PickTrashTarget()
		print("BagSaver: next to trash would be " .. (item and (item.link .. " (worth " .. BagSaver.GetMoneyString(item.worth or 0) .. ", " .. tostring(item.worthSource) .. ")") or "nothing - no safe junk"))
	elseif (msg == "junk") then
		print("BagSaver: Baganator junk source is " .. BagSaverBaganator.GetActivePluginLabel())
	elseif (msg == "reset") then
		BagSaver.SetConfigToDefaults()
	elseif (msg == "perf") then
		BagSaver.PrintPerformanceData()
	else
		BagSaver.ShowHelp()
	end
end

function BagSaver.PrintStackValues()
	local list = BagSaver.FindLeastValuableStacks(12)
	if #list == 0 then print("BagSaver: nothing in your bags it would ever consider"); return end
	print("BagSaver: cheapest stacks (vendor | AH stack -> after 5% cut and deposit):")
	for _, item in ipairs(list) do
		local vendor = (item.hasNoValue and 0 or (item.value or 0)) * item.count
		local ah = item.ahGross and (BagSaver.GetMoneyString(item.ahGross) .. " -> " .. BagSaver.GetMoneyString(math.max(0, item.ahNet or 0))) or (item.isSoulbound and "soulbound" or "no AH price")
		print("  " .. (item.count > 1 and (item.count .. "x ") or "") .. item.link .. ": " .. BagSaver.GetMoneyString(vendor) .. " | " .. ah
			.. (item.worthAuctioning and " |cff40ff40worth auctioning - never trashed|r" or ""))
	end
end

function BagSaver.ShowHelp()
	print("Slash commands (/bagsaver or /bs):")
	print(" /bs config: Open addon config menu (also under AddOns in Blizzard's Options menu)")
	print(" /bs junk:   Show which Baganator junk source BagSaver is using")
	print(" /bs trash:  Trash your least valuable junk now (a keybind for this is under Key Bindings > BagSaver)")
	print(" /bs next:   Show what would be trashed next (nothing is deleted)")
	print(" /bs foodtier <levels>: Food/drink/potions this many levels below you are outclassed and can be sold, if Keep Food or Keep Potions is off (default 15, 0 = keep all)")
	print(" /bs worthit: Keep slow sellers worth far more on the AH than at a vendor (on|off|ratio N|min <money>|chance N)")
	print(" /bs lootcheck on|off: Bags full while looting: trash the cheapest stack only for loot worth more, else leave the loot")
	print(" /bs quest:  List items kept because a quest in your log needs them")
	print(" /bs keep <item>: Never auto-sell this item for being \"Auction (never)\" (shift-click the item to paste its link)")
	print(" /bs plan:   Change which professions this character will learn later (also a button under /bs config)")
	print(" /bs tooltip: Toggle the net auction value lines in item tooltips")
	print(" /bs atrtips: Show or hide Auctionator's own Vendor/Auction tooltip lines")
	print(" /bs deposit [copper]: Show or set the minimum AH deposit (1 silver until your realm gets the 1 copper hotfix)")
	print(" /bs value:  List your cheapest stacks: vendor value, AH stack value after cut + deposit")
	print(" /bs reset:  Resets your config to defaults")
end

function BagSaver.PrintPerformanceData()
	if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
		UpdateAddOnMemoryUsage()
		local mem = GetAddOnMemoryUsage("BagSaver")
		print("BagSaver is currently using " .. mem .. " kbytes of memory")
	end
end

function BagSaver.DumpItem(item)
	for k,v in pairs(item) do
		print(k,v)
	end
end

--[[ Configuration methods --]]
function BagSaver.GetConfigValue(key)
	return BagSaverConfig[key]
end

function BagSaver.SetConfigValue(key, value)
	if (DefaultConfig[key] == value) then
		BagSaverConfig[key] = nil
	else
		BagSaverConfig[key] = value
	end
	if not PERSONAL[key] then BagSaver.ShareConfig() end
end

function BagSaver.SetConfigToDefaults()
	print("Resetting config to defaults (reload your UI to refresh the options panel)")
	wipe(BagSaverConfig)
	BagSaverConfig.seeded = true -- keep the defaults: don't copy another character's settings
	setmetatable(BagSaverConfig, {__index = DefaultConfig})
end

function BagSaver.GetMoneyString(money)
	return C.FormatMoney(money)
end

--[[ "Global" Vars --]]

DefaultConfig = {
	autoSell = true,
	autoSellBaganatorJunk = true,
	autoSellGrayItems = true,
	autoSellUnusableBoundItems = false,
	autoSellNonPrimaryBoundArmor = false,
	autoSellUselessForClass = false,
	autoTrashJunk = true,
	keepOneSlotFree = true,
	trashNonJunk = true,
	trashMaxWorth = 100,
	showNetTooltip = false,
	hideAuctionatorTips = true,
	autoSellNeverAuction = true,
	keepAHledgerAuction = true,
	grayIgnoresAHledger = true,
	keepHealthMana = true,
	keepFood = true,
	keepPotions = true,
	keepPetFood = true,
	outclassedLevels = 15,
	keepRecipes = true,
	keepReagents = false,
	lootWorthCheck = true,
	worthItException = true,
	worthItRatio = 3,
	worthItMin = 5000,
	worthItChance = 50,
	soulboundAHledgerTips = true,
	sellVendorOrEither = true,
	autoSellNonUpgrades = true,
	slowSell4 = false,
	slowSell2 = false,
	slowSell7 = false,
	slowSell0 = false,
	slowSell5 = false,
	slowSell9 = false,
	slowSell1 = false,
	slowSell3 = false,
	slowSell15 = false,
	slowKeep4 = "steady",
	slowKeep2 = "steady",
	slowKeep7 = "steady",
	slowKeep0 = "steady",
	slowKeep5 = "barely",
	slowKeep9 = "steady",
	slowKeep1 = "steady",
	slowKeep3 = "steady",
	slowKeep15 = "slow",
	findDisposableItems = true,
	exemptCraftingToolsFromDiscard = true,
	exemptFishingToolsFromDiscard = false,
}
