--[[

	Net auction value in item tooltips.
	Auctionator shows per-item Vendor and Auction prices. This adds the whole
	stack's "Vendor net" (what a vendor pays) and "Auction net" (sale minus
	the AH's 5% cut and the 24h deposit, counted as a cost because an unsold
	auction loses it). Same numbers BagSaver uses before trashing anything.

--]]

BagSaverTooltip = {}
local T = BagSaverTooltip

local function money(copper)
	return BagSaver.GetMoneyString(math.floor(copper or 0))
end

local function getItemInfo(link)
	local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	if not f then return {} end
	return { f(link) }
end

-- Stack size. Auctionator's own item buttons (the Selling tab's bag list and
-- the selected item) set the tooltip with SetHyperlink, which reports a count
-- of 1. Those buttons keep the real count in itemInfo.itemCount, so look at
-- the tooltip's owner first. Otherwise use the count the tooltip gave
-- (bags, bank, merchant, loot), and 1 when there's none.
function T.ResolveCount(tip, itemLink, itemCount)
	local owner = tip and tip.GetOwner and tip:GetOwner()
	if type(owner) == "table" then
		local info = owner.itemInfo
		if type(info) == "table" and tonumber(info.itemCount) and info.itemCount >= 1 then
			return info.itemCount
		end
	end
	local count = tonumber(itemCount)
	if count and count >= 1 then return count end
	return 1
end

-- Adds "Vendor net" and "Auction net" for the whole stack. Returns true if added.
function T.AddNetAuctionLines(tip, dbKeys, itemLink, itemCount)
	if not tip or not itemLink or type(dbKeys) ~= "table" or #dbKeys == 0 then return false end
	if BagSaver.GetConfigValue("showNetTooltip") == false then return false end
	local db = Auctionator and Auctionator.Database
	if not db or not db.GetFirstPrice then return false end

	local info = getItemInfo(itemLink)
	local bound = #info > 0 and Auctionator.Utilities and Auctionator.Utilities.IsBound
		and Auctionator.Utilities.IsBound(info)
	local count = T.ResolveCount(tip, itemLink, itemCount)
	local sellEach = tonumber(info[11]) or 0
	local vendor = sellEach * count
	local suffix = count > 1 and (" (" .. count .. ")") or ""

	tip:AddDoubleLine("Vendor net" .. suffix, "|cffffffff" .. money(vendor) .. "|r")

	local unit = db:GetFirstPrice(dbKeys)
	if bound or type(unit) ~= "number" or unit <= 0 then return true end
	T.lastCount = count
	local needed = T.MinProfitableStack(unit, sellEach)
	T.lastNeeded = needed or "never"
	-- "(needs N)" goes after Auctionator's "Auction" label; with Auctionator's
	-- lines hidden there isn't one, so it goes on "Auction net" instead.
	local label = "Auction net" .. suffix
	if not T.AnnotateAuctionLine(tip, needed) then
		label = label .. T.NeedsNote(needed)
	end
	local net, gross, deposit = T.AuctionNet(unit, count, sellEach)
	local color = net > vendor and "|cff40ff40" or "|cffaaaaaa"
	tip:AddDoubleLine(label, color .. (net < 0 and "-" or "") .. money(math.abs(net)) .. "|r")
	return true
end

-- Net for a stack: sale minus the 5% cut minus the 24h deposit (counted as a cost).
function T.AuctionNet(unit, count, sellEach)
	local gross = unit * count
	local deposit = BagSaver.GetDepositEstimate({ value = sellEach, count = count })
	return math.floor(gross * (1 - BagSaver.AH_CUT)) - deposit, gross, deposit
end

-- Smallest stack that earns more on the AH than at a vendor, listing at 1c
-- under the lowest price seen. Same costs as Auction net: 5% cut and the 24h
-- deposit (counted as a cost). Returns a number, or nil if no stack up to
-- 1000 beats the vendor (per item, the AH has to pay more than about 1.37x
-- the vendor price, since the deposit is 30% of vendor value and the cut 5%).
T.MAX_NEEDED = 1000

function T.MinProfitableStack(lowestUnit, sellEach)
	local unit = math.max(1, (tonumber(lowestUnit) or 0) - 1)
	sellEach = tonumber(sellEach) or 0
	for n = 1, T.MAX_NEEDED do
		local net = T.AuctionNet(unit, n, sellEach)
		if net > sellEach * n then return n end
	end
	return nil
end

local function auctionLabel()
	local L = Auctionator and Auctionator.Locales and Auctionator.Locales.Apply
	if L then
		local ok, text = pcall(L, "AUCTION")
		if ok and type(text) == "string" and text ~= "" then return text end
	end
	return "Auction"
end

local function stripColors(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function T.NeedsNote(needed)
	return " |cffaaaaaa(" .. (needed and ("needs " .. needed) or "never") .. ")|r"
end

-- Puts "(needs N)" right after Auctionator's "Auction" label.
function T.AnnotateAuctionLine(tip, needed)
	T.lastAnnotate = "no tooltip"
	local name = tip and tip.GetName and tip:GetName()
	if not name or not tip.NumLines then return false end
	local label = auctionLabel()
	local note = T.NeedsNote(needed)
	T.lastAnnotate = "no line matching '" .. label .. "' in " .. name .. " (" .. tip:NumLines() .. " lines)"
	for i = 1, tip:NumLines() do
		local fs = _G[name .. "TextLeft" .. i]
		local text = fs and fs.GetText and fs:GetText()
		if type(text) == "string" then
			local plain = stripColors(text)
			-- exactly "Auction" or "Auction xN" (Auctionator's stack price); leaves
			-- "Auction Age" and the like alone
			if plain == label or plain:match("^" .. label:gsub("%p", "%%%0") .. " x%d+$") then
				if not plain:find("(needs ", 1, true) and not plain:find("(never)", 1, true) then
					local at = text:find(label, 1, true) or 1
					local stop = at + #label - 1
					fs:SetText(text:sub(1, stop) .. note .. text:sub(stop + 1))
				end
				T.lastAnnotate = "added to line " .. i
				return true
			end
		end
	end
	return false
end

-- /bs tipdebug: what the last tooltip looked like, for troubleshooting.
function T.DebugLast()
	print("BagSaver tooltip: installed=" .. tostring(T.installed) .. ", last annotate: " .. tostring(T.lastAnnotate)
		.. ", last count used: " .. tostring(T.lastCount) .. ", last needs: " .. tostring(T.lastNeeded))
	local tip = GameTooltip
	if tip and tip.NumLines and tip:IsShown() then
		for i = 1, tip:NumLines() do
			local fs = _G["GameTooltipTextLeft" .. i]
			print("  " .. i .. ": " .. tostring(fs and fs:GetText()):gsub("|", "||"))
		end
	end
end

-- Turns Auctionator's own Vendor and Auction tooltip lines off (or back on
-- with /bs atrtips), so they don't repeat what AHLedger and BagSaver show.
-- Auctionator still prices the tooltip, so BagSaver's lines keep working.
function T.ApplyAuctionatorTips()
	local C = Auctionator and Auctionator.Config
	if not (C and C.Set and C.Options and AUCTIONATOR_CONFIG) then return false end
	local show = BagSaver.GetConfigValue("hideAuctionatorTips") == false
	return pcall(function()
		C.Set(C.Options.VENDOR_TOOLTIPS, show)
		C.Set(C.Options.AUCTION_TOOLTIPS, show)
	end)
end

do
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_LOGIN")
	f:SetScript("OnEvent", function(self)
		T.ApplyAuctionatorTips()
		self:UnregisterAllEvents()
	end)
end

function T.Install()
	if T.installed then return true end
	if not (Auctionator and Auctionator.Tooltip and Auctionator.Tooltip.ShowTipWithPricingDBKey) then
		return false
	end
	hooksecurefunc(Auctionator.Tooltip, "ShowTipWithPricingDBKey", function(tip, dbKeys, itemLink, itemCount)
		local ok = pcall(T.AddNetAuctionLines, tip, dbKeys, itemLink, itemCount)
		if ok and tip and tip.Show and not (Auctionator.Constants and Auctionator.Constants.IsRetail) then
			tip:Show() -- resize for the new lines
		end
	end)
	T.installed = true
	return true
end

-- Auctionator loads first (OptionalDeps); retry on login in case it was late.
if not T.Install() then
	local f = CreateFrame("Frame")
	f:RegisterEvent("ADDON_LOADED")
	f:RegisterEvent("PLAYER_LOGIN")
	f:SetScript("OnEvent", function(self)
		if T.Install() then self:UnregisterAllEvents() end
	end)
end

--[[ Soulbound items: AHledger's block doesn't know a soulbound item can't be
	auctioned, so it can say "Auction it" or show prices that don't apply.
	Right after AHledger adds its block, BagSaver rewrites it on soulbound
	items to one line: "AHledger · <market>  soulbound: can't be auctioned",
	then "Vendor it  pays X" (or that no vendor buys it). The rest of the block
	is blanked. Option soulboundAHledgerTips (on by default).

	Only AHledger's own lines are touched: from its "AHledger" header down to
	the end of its block (the next blank line, or the end of the tooltip). --]]

local SOULBOUND = { [ITEM_SOULBOUND or "Soulbound"] = true }
if ITEM_ACCOUNTBOUND then SOULBOUND[ITEM_ACCOUNTBOUND] = true end
if ITEM_BNETACCOUNTBOUND then SOULBOUND[ITEM_BNETACCOUNTBOUND] = true end
local TIPS = { GameTooltip = true, ItemRefTooltip = true, ShoppingTooltip1 = true, ShoppingTooltip2 = true }

local function line(tip, side, i)
	local name = tip.GetName and tip:GetName()
	return name and _G[name .. "Text" .. side .. i]
end

function T.FixSoulboundAHledger(tip, link)
	if BagSaver and BagSaver.GetConfigValue and BagSaver.GetConfigValue("soulboundAHledgerTips") == false then return false end
	if not tip or (tip.IsForbidden and tip:IsForbidden()) then return false end
	local name = tip.GetName and tip:GetName()
	if not name or not TIPS[name] then return false end
	local n = tip:NumLines() or 0
	local bound, header = false, nil
	for i = 1, n do
		local left = line(tip, "Left", i)
		local text = left and left:GetText()
		if text then
			if SOULBOUND[text] then bound = true end
			if not header and stripColors(text):find("^AHledger") then header = i end
		end
	end
	if not bound or not header then return false end
	local last = header
	for i = header + 1, n do
		local text = line(tip, "Left", i) and line(tip, "Left", i):GetText()
		if not text or text == " " or text == "" then break end
		last = i
	end
	local vendor = link and select(11, GetItemInfo(link)) or 0
	local right = line(tip, "Right", header)
	if right then
		right:SetText("|cff808080soulbound: can't be auctioned|r")
		right:Show()
	end
	local verdict = (vendor and vendor > 0)
		and ("|cffffd23fVendor it|r|cff808080   pays " .. money(vendor) .. "|r")
		or "|cff808080No vendor buys it|r"
	for i = header + 1, last do
		local l, r = line(tip, "Left", i), line(tip, "Right", i)
		if i == header + 1 then
			if l then l:SetText(verdict) end
		else
			if l then l:SetText("") ; l:Hide() end
		end
		if r then r:SetText("") ; r:Hide() end
	end
	if last == header then
		tip:AddLine(verdict)
	end
	if tip.Show then tip:Show() end
	return true
end

-- Registered after AHledger's own tooltip hook (AHledger loads first), so its
-- block is already there.
local function onItemTooltip(tip)
	if not tip or (tip.IsForbidden and tip:IsForbidden()) or not tip.GetItem then return end
	local _, link = tip:GetItem()
	pcall(T.FixSoulboundAHledger, tip, link)
end

function T.InstallSoulboundFix()
	if T.soulboundInstalled then return end
	T.soulboundInstalled = true
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItemTooltip)
		return
	end
	for name in pairs(TIPS) do
		local tip = _G[name]
		if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", onItemTooltip) end
	end
end

-- After PLAYER_LOGIN, so AHledger (which hooks tooltips when it starts up) is first.
do
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_LOGIN")
	f:SetScript("OnEvent", function(self)
		self:UnregisterAllEvents()
		if C_Timer and C_Timer.After then C_Timer.After(0, T.InstallSoulboundFix) else T.InstallSoulboundFix() end
	end)
end
