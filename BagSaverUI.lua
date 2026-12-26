--[[

	UI element creation/tracking for BagSaver

--]]


--[[ Globals --]]
BagSaverUI = {}

local C = BagSaverCompat

--[[ Main addon frame creation and main local vars ]]--
local DisposableItemFrames = {}
BagSaverUI["DisposableItemFrames"] = DisposableItemFrames

local function CreatePanel(name, parentName, title, description)
	local panel = CreateFrame("Frame", name, UIParent)
	panel.name = title
	panel.parent = parentName
	panel.okay = function (self) return end
	panel.cancel = function (self) return end
	panel:Hide()

	local panelTitle = panel:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
	panelTitle:SetPoint('TOPLEFT', 16, -16)
	panelTitle:SetText(title)

	local panelDesc = panel:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
	panelDesc:SetHeight(32)
	panelDesc:SetPoint('TOPLEFT', panelTitle, 'BOTTOMLEFT', 0, -8)
	panelDesc:SetPoint('RIGHT', panel, -32, 0)
	panelDesc:SetNonSpaceWrap(true)
	panelDesc:SetJustifyH('LEFT')
	panelDesc:SetJustifyV('TOP')
	panelDesc:SetText(description or "")

	return panel, panelDesc
end

--[[ Config UI --]]
function BagSaverUI.CreateConfigMenu()
	local _, addonTitle, addonNotes = C.GetAddOnInfo('BagSaver')
	local configPanel = CreatePanel("BagSaverConfigFrame", nil, "BagSaver", addonNotes)

	local professions = CreateFrame("Button", "BagSaverProfessionsButton", configPanel, "UIPanelButtonTemplate")
	professions:SetSize(180, 24)
	professions:SetPoint('TOPLEFT', 16, -80)
	professions:SetText("Planned Professions...")
	professions:SetScript('OnClick', function() BagSaverUI.ShowProfessionWindow() end)

	local autoSellConfigPanel = CreatePanel("BagSaverAutoSellConfigFrame", "BagSaver", "Auto-Sell Options",
		"These options allow you to control BagSaver's auto-selling features")

	local discardConfigPanel = CreatePanel("BagSaverDiscardConfigFrame", "BagSaver", "Discard Options",
		"These options control what BagSaver gets rid of when your bags are full")

	local autoSell = BagSaverUI.CreateCheckButton("Auto-Sell", autoSellConfigPanel,"Enable automatic selling of \"junk\" to vendors", "autoSell")
	autoSell:SetPoint('TOPLEFT', 10, -75)

	local baganatorTip = "Sell anything Baganator marks as junk. This follows the junk plugin chosen in Baganator's settings (Scrap, SellJunk, Vendor, Dejunk), or gray items if none is chosen."
	if not BagSaverBaganator.IsAvailable() then
		baganatorTip = baganatorTip .. "\n\n|cffff8080Baganator isn't loaded, so this option does nothing right now.|r"
	end
	local autoSellBaganatorJunk = BagSaverUI.CreateCheckButton("Baganator Junk", autoSellConfigPanel, baganatorTip, "autoSellBaganatorJunk")
	autoSellBaganatorJunk:SetPoint('TOPLEFT', 20, -100)
	BagSaverUI.SetupDependentControl(autoSell,autoSellBaganatorJunk)

	local autoSellGrayItems = BagSaverUI.CreateCheckButton("Gray Items", autoSellConfigPanel,"Consider gray items to be junk", "autoSellGrayItems")
	autoSellGrayItems:SetPoint('TOPLEFT', 20, -125)
	BagSaverUI.SetupDependentControl(autoSell,autoSellGrayItems)

	local autoSellUnusableBoundItems = BagSaverUI.CreateCheckButton("Unusable Soulbound Items", autoSellConfigPanel,"Consider Soulbound items that you could *never* equip to be junk", "autoSellUnusableBoundItems")
	autoSellUnusableBoundItems:SetPoint('TOPLEFT', 20, -150)
	BagSaverUI.SetupDependentControl(autoSell,autoSellUnusableBoundItems)

	local autoSellNonPrimaryBoundArmor = BagSaverUI.CreateCheckButton("Non-Primary Soulbound Armor", autoSellConfigPanel,"Consider soulbound armor below your primary type (cloth, leather, mail, plate) to be junk. Below level 40, leather still counts for Hunters/Shamans and mail for Warriors/Paladins.", "autoSellNonPrimaryBoundArmor")
	autoSellNonPrimaryBoundArmor:SetPoint('TOPLEFT', 20, -175)
	BagSaverUI.SetupDependentControl(autoSell,autoSellNonPrimaryBoundArmor)

	local uselessTip = "Consider soulbound weapons your class can't really use (melee weapons for Hunters, bows/guns/crossbows for everyone else) to be junk"
	if C.IsForever then
		uselessTip = uselessTip .. "\n\n|cffff8080Does nothing in WoW Forever: Hunters use melee weapons and Warriors/Rogues use bows and guns there. Gear you can't equip at all is handled by \"Unusable Soulbound Items\".|r"
	end
	local autoSellUselessForClass = BagSaverUI.CreateCheckButton("Soulbound Useless Items", autoSellConfigPanel, uselessTip, "autoSellUselessForClass")
	autoSellUselessForClass:SetPoint('TOPLEFT', 20, -200)
	BagSaverUI.SetupDependentControl(autoSell,autoSellUselessForClass)

	local autoSellNeverAuction = BagSaverUI.CreateCheckButton("Never Worth Auctioning", autoSellConfigPanel, "Sell gray/white trade goods, reagents, gems and miscellaneous items that can never earn more on the auction house than at a vendor - the tooltip's \"Auction (never)\": even listed 1c under the lowest price Auctionator has seen, no stack size beats the vendor after the 5% cut and the deposit. Needs an Auctionator price; never gear, consumables, bags, recipes or quest items. /bs keep <item> protects an item.", "autoSellNeverAuction")
	autoSellNeverAuction:SetPoint('TOPLEFT', 20, -225)
	BagSaverUI.SetupDependentControl(autoSell,autoSellNeverAuction)
	local keepAHledger = BagSaverUI.CreateCheckButton("Keep AHledger \"Auction it\" Items", autoSellConfigPanel, "Never sell or trash an item AHledger's tooltip says to auction (\"Auction it\": its median is at least 1.5x what a vendor pays). Only \"Vendor it\" and \"Auction or vendor\" items (and ones AHledger has no price for) are sold. Soulbound items can't be auctioned, so this doesn't keep them.", "keepAHledgerAuction")
	keepAHledger:SetPoint('TOPLEFT', 20, -250)
	local nonUpgrades = BagSaverUI.CreateCheckButton("Gear That Isn't an Upgrade", autoSellConfigPanel, "Sell common and uncommon gear that FairPrice says isn't an upgrade for you (scored with your stat priority against what you wear; also weapons and armor you're not trained in) when AHledger says \"Vendor it\" or \"Auction or vendor\". Soulbound gear can't be auctioned, so it only has to fail the upgrade test. Needs FairPrice. /bs keep <item> protects an item.", "autoSellNonUpgrades")
	nonUpgrades:SetPoint('TOPLEFT', 20, -275)
	BagSaverUI.SetupDependentControl(autoSell,nonUpgrades)
	local grayIgnores = BagSaverUI.CreateCheckButton("Gray Items Even If AHledger Says \"Auction it\"", autoSellConfigPanel, "No recipe uses a gray item, so its only real use is the vendor. AHledger often says \"Auction it\" anyway, because people list grays far above vendor price and expired listings look like sales. With this on, gray items are sold (and can be trashed) like any junk. Never quest items. /bs keep <item> protects an item.", "grayIgnoresAHledger")
	grayIgnores:SetPoint('TOPLEFT', 20, -300)
	BagSaverUI.SetupDependentControl(autoSell,grayIgnores)
	local keepHealthMana = BagSaverUI.CreateCheckButton("Keep Health and Mana Items", autoSellConfigPanel, "Never sell or trash food, drink, healing and mana potions, bandages, or anything else whose \"Use:\" line restores health or mana, whatever any other rule or AHledger says. Outclassed ones (needing 15+ levels below yours) are let go unless Keep Food and Drink or Keep Potions is on; bandages are always kept. /bs foodtier to change the levels.", "keepHealthMana")
	keepHealthMana:SetPoint('TOPLEFT', 20, -325)
	local keepRecipes = BagSaverUI.CreateCheckButton("Keep Recipes for Your Professions", autoSellConfigPanel, "Never sell or trash a recipe for a profession you have or plan to learn (even one you can't learn yet), whatever any other rule or AHledger says. A recipe you already know can still be sold.", "keepRecipes")
	keepRecipes:SetPoint('TOPLEFT', 260, -325)
	local keepReagents = BagSaverUI.CreateCheckButton("Keep Reagents for Your Professions", autoSellConfigPanel, "Never sell or trash a reagent used by a profession you have or plan to learn, whatever any other rule or AHledger says. With this off, reagents follow the other rules: \"Auction it\" ones are kept for the auction house by sales pace, the rest are sold.", "keepReagents")
	keepReagents:SetPoint('TOPLEFT', 260, -425)
	local soulTips = BagSaverUI.CreateCheckButton("Soulbound Items: AHledger Tooltip Says Vendor It", autoSellConfigPanel, "Soulbound items can't be auctioned, but AHledger's tooltip block doesn't know that. On soulbound items, BagSaver replaces the block with one line: \"soulbound: can't be auctioned\" and \"Vendor it\" with what a vendor pays.", "soulboundAHledgerTips")
	soulTips:SetPoint('TOPLEFT', 20, -350)
	local verdictSell = BagSaverUI.CreateCheckButton("AHledger \"Vendor it\" and \"Either\" Items", autoSellConfigPanel, "AHledger's verdict comes first: sell anything it says to vendor, or that a vendor pays about the median for, whatever its sales pace. The Keep by Sales Pace settings then only decide about \"Auction it\" items. Never gear (the upgrade rule decides), quest items, bags, rare or better, your keep list, or recipes and reagents you chose to keep for your professions.", "sellVendorOrEither")
	verdictSell:SetPoint('TOPLEFT', 20, -375)
	BagSaverUI.SetupDependentControl(autoSell,verdictSell)
	local keepFood = BagSaverUI.CreateCheckButton("Keep Food and Drink", autoSellConfigPanel, "Never sell or trash food or drink, whatever its level, price or sales pace.", "keepFood")
	keepFood:SetPoint('TOPLEFT', 20, -400)
	local keepPotions = BagSaverUI.CreateCheckButton("Keep Potions and Elixirs", autoSellConfigPanel, "Never sell or trash potions, elixirs or flasks, whatever their level, price or sales pace.", "keepPotions")
	keepPotions:SetPoint('TOPLEFT', 260, -400)
	local keepPetFood = BagSaverUI.CreateCheckButton("Keep Food Your Pet Eats", autoSellConfigPanel, "Hunters: never sell or trash anything your pet can eat, raw meat and fish included. Follows the pet you have out, and remembers its diet while it's dismissed. Food too low level for your pet isn't kept by this. Needs Questie.", "keepPetFood")
	keepPetFood:SetPoint('TOPLEFT', 20, -425)

	local autoTrashJunk = BagSaverUI.CreateCheckButton("Auto-Trash Junk When Bags Are Full", discardConfigPanel,"When your bags fill up, destroy your least valuable junk (same junk rules as auto-sell; never tradeskill tools, ammo, quivers or soul shards, and never a stack worth auctioning). No confirmation, no window: WoW needs a key press or click to delete items, so it happens on the next key you press or the next click in the game world (moving, casting, looting...).", "autoTrashJunk")
	autoTrashJunk:SetPoint('TOPLEFT', 10, -75)

	local keepOneSlotFree = BagSaverUI.CreateCheckButton("Keep a Slot Open", discardConfigPanel,"Clear junk when you're down to 1 free slot instead of waiting until you're completely full, so looting never fails with \"Inventory is full\". Turn off to only trash when your bags are completely full (you keep a little more junk to vendor).", "keepOneSlotFree")
	keepOneSlotFree:SetPoint('TOPLEFT', 20, -100)
	BagSaverUI.SetupDependentControl(autoTrashJunk,keepOneSlotFree)

	local trashNonJunk = BagSaverUI.CreateCheckButton("Also Trash Cheaper Non-Junk", discardConfigPanel,"When a gray or white stack that isn't junk is worth less than your cheapest junk, trash it instead. Only stacks with a known value count (an Auctionator price, or a soulbound item's vendor price). Never greens or better, and never anything worth auctioning: the whole stack's AH price after the 5% cut and the 24h deposit (30% of its vendor value) has to be below its vendor price.", "trashNonJunk")
	trashNonJunk:SetPoint('TOPLEFT', 20, -125)
	BagSaverUI.SetupDependentControl(autoTrashJunk,trashNonJunk)

	local findDisposableItems = BagSaverUI.CreateCheckButton("Find Discardable Items", discardConfigPanel,"If there's no junk to trash, show your least valuable gray/white stacks. Click one to destroy it.", "findDisposableItems")
	findDisposableItems:SetPoint('TOPLEFT', 10, -150)

	local exemptCraftingToolsFromDiscard = BagSaverUI.CreateCheckButton("Ignore Crafting Tools", discardConfigPanel,"Ignore tools used by a tradeskill", "exemptCraftingToolsFromDiscard")
	exemptCraftingToolsFromDiscard:SetPoint('TOPLEFT', 20, -175)
	BagSaverUI.SetupDependentControl(findDisposableItems,exemptCraftingToolsFromDiscard)

	local exemptFishingToolsFromDiscard = BagSaverUI.CreateCheckButton("Ignore Fishing Tools", discardConfigPanel,"Ignore fishing baubles, lures, etc.", "exemptFishingToolsFromDiscard")
	exemptFishingToolsFromDiscard:SetPoint('TOPLEFT', 20, -200)
	BagSaverUI.SetupDependentControl(findDisposableItems,exemptFishingToolsFromDiscard)

	local slowPanel, slowDesc = CreatePanel("BagSaverSlowSellConfigFrame", "BagSaver", "Keep by Sales Pace",
		"Items AHledger says to auction (or \"Auction or vendor\") are kept for the auction house if they sell at least as fast as you choose here, "
		.. "using the pace in AHledger's tooltip. Slower ones are auto-sold to the vendor. \"Barely sells\" keeps everything. "
		.. "Defaults are the typical pace for each category on your realm (marked \"typical\").")
	slowDesc:SetHeight(48)
	local header = slowPanel:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
	header:SetPoint('TOPLEFT', 170, -84)
	header:SetText("Keep it if it at least...")
	local lastY
	for i, entry in ipairs(BagSaver.SLOW_CLASSES) do
		local y = -104 - (i - 1) * 32
		lastY = y
		BagSaverUI.CreateKeepDropdown(slowPanel, entry[1], entry[2], entry[3], y)
	end
	local note = slowPanel:CreateFontString(nil, 'ARTWORK', 'GameFontDisableSmall')
	note:SetPoint('TOPLEFT', 16, lastY - 40)
	note:SetPoint('RIGHT', slowPanel, -32, 0)
	note:SetJustifyH('LEFT')
	note:SetText("Never sells soulbound items (the Auto-Sell rules cover those), rare or better items, anything on your keep list (/bs keep <item>), "
		.. "or items AHledger has no sales pace for. Armor and weapons are only sold when FairPrice says they aren't an upgrade for you. "
		.. "Needs AHledger and Auto-Sell turned on.")

	local worthIt = BagSaverUI.CreateCheckButton("Keep slow sellers that are worth the wait", slowPanel,
		"A slow seller is kept for the auction house anyway when it sold this past week, has at least a 50% chance to sell within 2 weeks of relisting, "
		.. "and its auction value (after the 5% cut) is at least 3x the vendor price and 50s more. Change the numbers with /bs worthit.", "worthItException")
	worthIt:SetPoint('TOPLEFT', 16, lastY - 100)
	C.RegisterSettingsPanels(configPanel, {autoSellConfigPanel, discardConfigPanel, slowPanel})
end

function BagSaverUI.CreateDisposableItemFrame(numItems)
	local DisposableItemFrame = CreateFrame("Frame","BagSaverDisposableItemFrame"..numItems,UIParent,"BackdropTemplate")
	tinsert(UISpecialFrames,DisposableItemFrame:GetName())
	DisposableItemFrame:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } } );
	DisposableItemFrame:SetPoint("TOP",0,-133)
	DisposableItemFrame:SetWidth(370)
	DisposableItemFrame:SetHeight(70 + (37 * numItems))
	DisposableItemFrame:SetFrameStrata("DIALOG")
	DisposableItemFrame:EnableMouse(true)
	local DisposableItemsText = DisposableItemFrame:CreateFontString(DisposableItemFrame:GetName().."Text", 'ARTWORK', 'GameFontNormal')
	DisposableItemsText:SetPoint('TOP', 0, -16)
	DisposableItemsText:SetWidth(330)
	DisposableItemsText:SetJustifyH("CENTER")
	DisposableItemsText:SetText("Your least valuable stacks (auction house value).\nClick one to destroy it.")
	local DisposableItemCloseButton = CreateFrame("Button",DisposableItemFrame:GetName().."CloseButton",DisposableItemFrame,"UIPanelCloseButton")
	DisposableItemCloseButton:SetPoint("TOPRIGHT",0,0)
	DisposableItemFrame.itemButtons = {}
	for i=1,numItems do
		local itemButton = BagSaverUI.CreateItemButton(DisposableItemFrame:GetName().."Button"..i,DisposableItemFrame)
		itemButton:SetPoint("TOP",DisposableItemsText,"BOTTOM",-120,-10-(37*(i-1)))
		tinsert(DisposableItemFrame.itemButtons,itemButton)
	end
	DisposableItemFrame:Hide()

	return DisposableItemFrame
end

local function GetCheckButtonText(button)
	return button.Text or button.text or _G[button:GetName() .. 'Text']
end

function BagSaverUI.CreateCheckButton(name, parent, tooltipText, configKey)
	local button = CreateFrame('CheckButton', parent:GetName() .. name:gsub("%W", ""), parent, 'UICheckButtonTemplate')
	local label = GetCheckButtonText(button)
	if label then
		label:SetFontObject("GameFontHighlight")
		label:SetText(name)
	end
	button.labelText = label
	button:SetChecked(BagSaver.GetConfigValue(configKey) and true or false)
	button:SetScript('OnShow', function(self)
		self:SetChecked(BagSaver.GetConfigValue(configKey) and true or false)
	end)
	button:SetScript('OnClick', function(self)
		if self:GetChecked() then
			BagSaver.SetConfigValue(configKey, true)
		else
			BagSaver.SetConfigValue(configKey, false)
		end
		if ( self.dependentControls ) then
			for _, control in pairs(self.dependentControls) do
				if self:GetChecked() then
					control:Enable()
				else
					control:Disable()
				end
			end
		end
	end)
	button:SetScript('OnEnter', function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(tooltipText, nil, nil, nil, 1, true)
		GameTooltip:Show() end)
	button:SetScript('OnLeave', function(self) GameTooltip:Hide() end)

	return button
end

-- Asks which professions this character will learn later. The ones you have
-- are ticked and locked: the game already tells BagSaver about those.
local professionWindow
function BagSaverUI.ShowProfessionWindow()
	local f = professionWindow
	if not f then
		f = CreateFrame("Frame", "BagSaverProfessionFrame", UIParent, "BackdropTemplate")
		professionWindow = f
		tinsert(UISpecialFrames, "BagSaverProfessionFrame") -- Escape closes it
		f:SetBackdrop({bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 }})
		f:SetSize(370, 270)
		f:SetPoint("CENTER", 0, 80)
		f:SetFrameStrata("DIALOG")
		f:EnableMouse(true)
		local title = f:CreateFontString(nil, 'ARTWORK', 'GameFontNormalLarge')
		title:SetPoint('TOP', 0, -20)
		title:SetText("BagSaver: professions")
		local text = f:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
		text:SetPoint('TOP', 0, -44)
		text:SetWidth(320)
		text:SetText("Tick any this character will learn later, and BagSaver keeps their recipes (and reagents, if that setting is on). The ones you have are found automatically.")
		f.checks = {}
		for i, name in ipairs(BagSaver.CRAFTS) do
			local check = CreateFrame('CheckButton', "BagSaverProfessionCheck" .. i, f, 'UICheckButtonTemplate')
			check:SetPoint('TOPLEFT', (i - 1) % 2 == 0 and 24 or 190, -84 - math.floor((i - 1) / 2) * 26)
			check.label = GetCheckButtonText(check)
			if check.label then check.label:SetFontObject("GameFontHighlight") end
			f.checks[name] = check
		end
		local done = CreateFrame("Button", "BagSaverProfessionDone", f, "UIPanelButtonTemplate")
		done:SetSize(110, 24)
		done:SetPoint('BOTTOM', 0, 20)
		done:SetText("Done")
		done:SetScript('OnClick', function()
			local known, planned = BagSaver.KnownProfessions(), {}
			for name, check in pairs(f.checks) do
				if check:GetChecked() and not known[name] then planned[name] = true end
			end
			BagSaver.SetPlannedProfessions(planned)
			BagSaver.SetConfigValue("professionsAsked", true)
			f:Hide()
		end)
	end
	local known = BagSaver.KnownProfessions()
	local planned = BagSaver.GetConfigValue("plannedProfessions") or {}
	for name, check in pairs(f.checks) do
		local have = known[name] ~= nil
		if check.label then check.label:SetText(name .. (have and " |cff808080(learned)|r" or "")) end
		check:SetChecked(have or planned[name] == true)
		if have then check:Disable() else check:Enable() end
	end
	f:Show()
end

-- One row on the Keep by Sales Pace page: the category name and a dropdown
-- of keep settings. Falls back to a button that cycles through them if the
-- client has no dropdown menus.
local function keepLabel(value)
	for _, opt in ipairs(BagSaver.KEEP_OPTIONS) do
		if opt[1] == value then return opt[2] end
	end
	return value
end

function BagSaverUI.CreateKeepDropdown(parent, classID, label, examples, y)
	local text = parent:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
	text:SetPoint('TOPLEFT', 20, y - 6)
	text:SetText(label)
	local tip = label .. (examples and (" (" .. examples .. ")") or "")
		.. ": keep an item AHledger says to auction if its tooltip pace is at least this fast. Slower ones are auto-sold to the vendor. \"Barely sells\" keeps everything."
	local function current() return BagSaver.SlowKeepSetting(classID) end

	if UIDropDownMenu_Initialize and UIDropDownMenu_CreateInfo then
		local dd = CreateFrame("Frame", "BagSaverKeepPace" .. classID, parent, "UIDropDownMenuTemplate")
		dd:SetPoint('TOPLEFT', 150, y)
		if UIDropDownMenu_SetWidth then UIDropDownMenu_SetWidth(dd, 230) end
		UIDropDownMenu_Initialize(dd, function(self, level)
			for _, opt in ipairs(BagSaver.KEEP_OPTIONS) do
				local info = UIDropDownMenu_CreateInfo()
				local default = BagSaver.DefaultSlowKeep(classID)
				info.text = opt[2] .. (default == opt[1] and " |cff808080(typical)|r" or "")
				info.value = opt[1]
				info.checked = current() == opt[1]
				info.func = function()
					BagSaver.SetSlowKeep(classID, opt[1])
					UIDropDownMenu_SetText(dd, opt[2])
				end
				UIDropDownMenu_AddButton(info, level)
			end
		end)
		UIDropDownMenu_SetText(dd, keepLabel(current()))
		dd:HookScript('OnShow', function() UIDropDownMenu_SetText(dd, keepLabel(current())) end)
		dd:HookScript('OnEnter', function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, nil, nil, nil, 1, true)
			GameTooltip:Show()
		end)
		dd:HookScript('OnLeave', function() GameTooltip:Hide() end)
		return dd
	end

	local button = CreateFrame("Button", "BagSaverKeepPace" .. classID, parent, "UIPanelButtonTemplate")
	button:SetPoint('TOPLEFT', 165, y)
	button:SetSize(250, 22)
	button:SetText(keepLabel(current()))
	button:SetScript('OnShow', function(self) self:SetText(keepLabel(current())) end)
	button:SetScript('OnClick', function(self)
		local order, now = BagSaver.KEEP_OPTIONS, current()
		local nextValue = order[1][1]
		for i, opt in ipairs(order) do
			if opt[1] == now then nextValue = order[i % #order + 1][1] end
		end
		BagSaver.SetSlowKeep(classID, nextValue)
		self:SetText(keepLabel(nextValue))
	end)
	button:SetScript('OnEnter', function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(tip .. "\n\nClick to change.", nil, nil, nil, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript('OnLeave', function() GameTooltip:Hide() end)
	return button
end

function BagSaverUI.CreateItemButton(name, parent, item)
	-- Some clients (WoW Forever 1.60) don't have ItemButtonTemplate, so fall
	-- back to a plain button with its own icon and count.
	local ok, itemButton = pcall(CreateFrame, "Button", name, parent, "ItemButtonTemplate")
	if not ok or not itemButton then
		itemButton = CreateFrame("Button", name, parent)
		itemButton.bsPlain = true
		local icon = itemButton:CreateTexture(name .. "IconTexture", "BORDER")
		icon:SetAllPoints()
		itemButton.icon = icon
		local count = itemButton:CreateFontString(name .. "Count", "OVERLAY", "NumberFontNormal")
		count:SetPoint("BOTTOMRIGHT", -2, 2)
		itemButton.Count = count
		itemButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	end
	local itemTexture = itemButton:CreateTexture(nil,"ARTWORK")
	itemTexture:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
	itemTexture:SetWidth(140)
	itemTexture:SetHeight(62)
	itemTexture:SetPoint("LEFT",30,0)
	local itemFont = itemButton:CreateFontString(nil,"ARTWORK","GameFontNormal")
	itemFont:SetWidth(103)
	itemFont:SetHeight(38)
	itemFont:SetJustifyH("LEFT")
	itemFont:SetPoint("LEFT",itemButton,"RIGHT",8,0)
	local itemExtraFont = itemButton:CreateFontString(nil,"ARTWORK","GameFontNormal")
	itemExtraFont:SetWidth(140)
	itemExtraFont:SetHeight(38)
	itemExtraFont:SetJustifyH("LEFT")
	itemExtraFont:SetPoint("LEFT",itemFont,"RIGHT",12,0)
	itemButton.bsNameText = itemFont
	itemButton.bsExtraText = itemExtraFont

	itemButton:Show()
	itemButton:SetHeight(37)
	itemButton:SetWidth(37)

	return itemButton
end

function BagSaverUI.SetItemButtonInfo(itemButton, item)
	if ( item and type(item) == "table" ) then
		itemButton.link = item.link
		if SetItemButtonTexture and not itemButton.bsPlain then
			SetItemButtonTexture(itemButton, item.texture)
		else
			local icon = itemButton.icon or _G[itemButton:GetName().."IconTexture"]
			if icon then icon:SetTexture(item.texture) end
		end
		if SetItemButtonCount and not itemButton.bsPlain then
			SetItemButtonCount(itemButton, item.count or 1)
		else
			local countText = itemButton.Count or _G[itemButton:GetName().."Count"]
			if countText then
				countText:SetText((item.count or 1) > 1 and item.count or "")
			end
		end
		itemButton.bsNameText:SetTextColor(C.GetItemQualityColor(item.quality))
		itemButton.bsNameText:SetText(item.name)
		itemButton.bsExtraText:SetTextColor(1, 1, 1, 1)
		local worth = item.worth or (item.count * (item.value or 0))
		local label = ({ah = "AH value:", vendor = "Vendor value:", bound = "Soulbound, vendor:", noah = "No AH price, vendor:"})[item.worthSource or ""] or "Value:"
		itemButton.bsExtraText:SetText(label .. "\n " .. BagSaver.GetMoneyString(worth))

		itemButton:SetScript("OnEnter", function(self) if ( self.link ) then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") GameTooltip:SetHyperlink(self.link) end end)
		itemButton:SetScript("OnLeave", function(self) GameTooltip:Hide() end)
		-- The click itself is the key/mouse press WoW requires for deleting,
		-- so one click destroys the stack - no dragging it out of your bags.
		itemButton:SetScript("OnClick", function(self,button,down)
			if C.GetContainerItemLink(item.bag,item.slot) ~= item.link then
				print("Inventory has changed, tried to use wrong item!")
				itemButton:GetParent():Hide()
				return
			end
			if BagSaver.TrashItem(item) then
				itemButton:GetParent():Hide()
			else
				print("BagSaver couldn't destroy " .. item.link .. " - try again")
			end
		end)
	end
end

function BagSaverUI.SetupDependentControl (dependency, control)
	if ( not dependency ) then
		return
	end

	assert(control)

	dependency.dependentControls = dependency.dependentControls or {}
	tinsert(dependency.dependentControls, control)

	local baseDisable, baseEnable = control.Disable, control.Enable
	control.Disable = function (self)
		baseDisable(self)
		if self.labelText then self.labelText:SetTextColor(GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b) end
	end
	control.Enable = function (self)
		baseEnable(self)
		if self.labelText then self.labelText:SetTextColor(HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b) end
	end
	if dependency:GetChecked() then
		control:Enable()
	else
		control:Disable()
	end
end
