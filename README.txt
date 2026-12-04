BagSaver will help you keep your bags as clean as possible.
I wrote this addon after having enough of my bags being full as I'm levelling/doing dailies/instancing. The goal of the addon will be to keep your bag slots clear of things you don't want, and assist you when your bag does somehow become full in finding the optimal (read: least valuable) item to discard to make room for something better.

All suggestions and feature requests are welcome!

Current features are:
Automated selling of gray items whenever a vendor window is opened
Automated selling of soulbound items that could not ever be equipped (i.e. quest reward staff taken by a Rogue to sell)
Automated selling of soulbound armor that is below your primary armor type (cloth, leather, mail, plate)
Finding the least valuable stack in your inventory for you when your bags are full and need a slot for new loot. 

Future features are:
Integration with economy addons for computing item value

Slash commands (/bagsaver or /bs):
/bs config:	Open addon config menu (also under AddOns in Blizzard's Options menu)
/bs junk:	Show which Baganator junk source BagSaver is using
/bs trash:	Trash your least valuable junk now
/bs reset:	Resets your config to defaults


ChangeLog:
0.10.02a-forever4
--------------------------------
New auto-sell option "Never Worth Auctioning" (on): sells gray/white trade goods,
  reagents, gems and misc items whose tooltip says "Auction (never)" - no stack
  beats the vendor even 1c under the lowest AH price, after cut and deposit.
  Needs an Auctionator price. /bs keep <item> protects an item.

0.10.02a-forever3
--------------------------------
Item tooltips add "Vendor net" and "Auction net" for the whole stack under
  Auctionator's Vendor/Auction lines. Auction net = sale - 5% AH cut - 24h
  deposit (counted as a cost: an unsold auction loses it). Green when it beats
  Vendor net. In Auctionator's Selling tab it uses the count on the item button
  (Auctionator itself reports 1 there). /bs tooltip toggles it.
Auctionator's "Auction" line gets "(needs N)": the smallest stack that earns
  more on the AH than at a vendor when listed 1c under the lowest price seen
  (after the cut and deposit), or "(never)".
Deposit: 15% of the stack's vendor value per 12 hours at a faction AH (30% for
  24h), never less than 1 silver. Blizzard's Nov 10 hotfix lowers that minimum
  to 1 copper "with realm restarts"; /bs deposit 1 switches once your realm has it.
  Trash decisions use the same numbers.

0.10.02a-forever2
--------------------------------
Never trashes a stack that's worth auctioning: BagSaver now values the whole
  stack at its Auctionator price minus the AH's 5% cut and a 24h deposit of at
  least 1 silver (now: Forever's deposit formula, see forever3). If that beats the vendor
  price, the stack is kept - junk included.
Non-junk is only trashed instead of junk when it's gray/white, has a known value
  and isn't worth auctioning. Greens or better are never auto-trashed.
New option "Also Trash Cheaper Non-Junk" (Discard panel) to turn that off.
Value is re-checked right before deleting, in case prices changed.
New /bs next (what would be trashed, nothing deleted) and /bs value (cheapest
  stacks with vendor and AH values).
Items a quest in your log still needs are never sold or trashed - not just quest
  items, but things like Linen Cloth or meat for a turn-in. Uses the quest log's
  objectives plus Questie's database (item objectives, items you must carry).
  /bs quest lists what's being kept and for which quest.

0.10.02a-forever1 (WoW Forever port)
--------------------------------
Runs on WoW Forever (interface 16001) and still on MoP Classic - same files
Forever uses Classic Era weapon rules, so BagSaver does too when it's running there:
  Hunters keep melee weapons (Raptor Strike, dual wield), Warriors/Rogues keep
  bows/guns/crossbows, Rogues can't use axes, Druids can't use polearms, etc.
  "Soulbound Useless Items" does nothing on Forever for that reason.
Ammo, quivers/ammo pouches and Soul Shards are never sold or trashed
New "Keep a Slot Open" (on by default): junk is cleared when you're down to 1 free
  slot, so looting never fails with "Inventory is full". Turn it off to only trash
  when completely full.
Clicks in the game world (looting, opening nodes, targeting) now trigger pending
  auto-trash too, not just key presses - the click that opens a corpse frees room
  before the loot arrives
Discard window: click a stack to destroy it (no more dragging it out of your bags)
Note: WoW Forever still only allows deleting items during a key press or click
  (DeleteCursorItem needs a hardware event), so trashing can't be 100% silent.
  Selling to vendors needs no key press and stays fully automatic.

0.10.02a-mop1 (Mists of Pandaria Classic port)
--------------------------------
Updated TOC for MoP Classic (5.5.x)
New "Baganator Junk" auto-sell option: sells whatever Baganator marks as junk,
  following the junk plugin chosen in Baganator (Scrap, SellJunk, Vendor, Dejunk)
  or gray items when none is chosen
Container, item, addon and settings APIs moved to C_* versions with fallbacks
Options panel registers with the new Settings UI
Item class/subclass IDs no longer depend on retail-only Enum entries (Warglaive etc.)
Demon Hunter / Evoker table entries no longer error on clients without those classes
Hunters: all melee weapons count as useless (MoP rules), not just non-polearms
Non-primary armor respects the level 40 armor switch (Hunter/Shaman, Warrior/Paladin)
Fishing poles are no longer treated as weapons
Selling is throttled so vendors don't drop sales; stops if the merchant closes
Fixed UI_ERROR_MESSAGE argument order (bags-full helper never triggered)
Fixed missing icons and quality colors in the discard helper window
Removed the sell confirmation prompt - junk is sold automatically at vendors
New: when bags are full, the least valuable junk is destroyed automatically - no
  prompt, no window. WoW only allows deleting items during a key press, so BagSaver
  does it on the next key you press anyway (moving, casting...). Your key still does
  its normal thing. Keybind (Key Bindings > BagSaver) and /bs trash trash on demand.
Tradeskill tools (Skinning Knife, Mining Pick, etc.) are never auto-sold
Smarter trashing: when bags are full it trashes whichever is worth less - your
  cheapest junk, or a non-junk stack with a known value (Auctionator price, or a
  soulbound item's vendor price). Items with no AH price are never auto-trashed.
Items saved in an equipment set are never sold, trashed or suggested
When bags are full and there's no junk, the discard window now shows the 3 stacks
  worth the least, using Auctionator's AH price x stack size (or vendor price when
  that's higher, the item is soulbound, or Auctionator has no price yet)

0.10.02a
--------------------------------
Fixed Polearm detection for Hunters

0.10.02
--------------------------------
Evoker support added
UI code updates for 10.0.2
Updated TOC for 10.0.2

0.10.0
--------------------------------
UI code updates for 10.0
Updated TOC for 10.0

0.9.1
--------------------------------
Fix Hunters trying to sell Legion Survival weapon
Updated TOC for 9.1

0.9.0
--------------------------------
Updated TOC for 9.0

0.8.3
--------------------------------
Updated TOC for 8.3
Refactored some code to account for AuctionHouse API changes

0.8.0
--------------------------------
Updated TOC for 8.0

0.7.0
--------------------------------
Added Demon Hunters and Warglaives to class/equipment tracking
Updated list of non-optimal equipment for classes that no longer change armor type at level 40
Updated TOC for 7.0.3

0.6.8.1
--------------------------------
Removed possible nil object from error line

0.6.8
--------------------------------
Added Gorepetal's Gentle Grasp to list of items to ignore for auto-sell
Updated TOC for 6.2.3


0.6.7
--------------------------------
Added Peon's Mining Pick to list of items to ignore for auto-sell, and made that functionality apply to unusable bound items
Updated TOC for 6.1.0

0.6.6
--------------------------------
Added list of miscellaneous items to ignore for auto-sell, only current entry is Vile Fumigator's Mask
Updated TOC for 6.0

0.6.5
--------------------------------
Bug fixed: BagSaver could try to auto-sell items that weren't armor because they were below your best armor type


0.6.4
--------------------------------
Update TOC for 5.4

0.6.3
--------------------------------
Update TOC for 5.3

0.6.2
--------------------------------
Fixed BagSaver mis-identifying shields

0.6.1
--------------------------------
Updated TOC for 5.2

0.6.0
--------------------------------
Fixed issue with detecting if items are soulbound

0.5.9
--------------------------------
Updated TOC for 5.1

0.5.8.1
--------------------------------
Fishing Poles are no longer considered weapons - fixes auto-selling of soulbound fishing poles for Hunters with the auto-sell Soulbound Useless Items option enabled

0.5.8
--------------------------------
Made BagSaver aware of the Monk class

0.5.7
--------------------------------
Updated option to sell useless items to only consider soulbound items.

0.5.6
--------------------------------
Updated addon for 5.0.4
Hunters now consider all non-ranged weapons to be unusable, and eligible for auto-sell if auto-sell unusable soulbound items option is enabled.
Rogues and Warriors now consider all ranged weapons to be unusable, and eligible for auto-sell if auto-sell unusable soulbound items option is enabled.
Relics are considered unusable by all classes (not really relevant since all Relics are now gray)
Added new option to sell useless items (i.e. weapons you can equip, but not use, like melee weapons for Hunters and ranged weapons for Warrior/Rogues).

0.5.5
--------------------------------
Updated TOC to 4.3

0.5.4
--------------------------------
Updated TOC to 4.2

0.5.3
--------------------------------
Updated TOC to 4.1
Included fishing items that do not "require" fishing to auto-sell exemption

0.5.2
--------------------------------
Updated Unusable Equipment table for Relics for 4.0.6


0.5.1
--------------------------------
Updated Unusable Equipment table for Relics replacing Librams/Idols/Sigils/Totems

0.5
--------------------------------
Updated TOC for 4.0
Added exclusion list for finding discardable items - you can now exempt crafting tools from being considered for discard!
Added exclusion of items that require engineering from auto-sell if you tell BagSaver to sell items below your best armor type
Redesigned options menu slightly
Refactored code for easier maintenance

0.4.1
--------------------------------
Updated TOC for 3.3
Added display of total value of sold items after auto-sell

0.4
--------------------------------
Final release of 0.4b2

0.4b2
--------------------------------
There were potential bugs with how BagSaver displayed the least valuable items in your inventory. These bugs have been fixed.
Least valuable item windows will now close when a slot opens up in your inventory.

0.4b
--------------------------------
New feature: BagSaver can now sell soulbound armor that is below your primary armor type (cloth, leather, mail, plate), off by default
Revision of least valuable stack feature: Now will only show you least valuable gray and white stack
BagSaver now displays the value of any item it sells or shows to you
Minor code refactoring/cleanup

0.3.1
--------------------------------
Improved implementation of Least Valuable stack feature:
Now shows three least valuable items
Does not use inflexible frame tech =)

0.3
--------------------------------
Initial implementation of finding the least valuable stack in your inventory for you to discard when your bags are full

0.2
--------------------------------
Proper release of previous betas
Made config UI a little more swizzy - dependent option checkboxes will disable themselves when their dependant option is disabled

0.2b2
--------------------------------
Weapon type identification was slightly off for daggers, wands, fishing poles, etc. This has been fixed.
Addon incorrectly thought Hunters can use wands. This has been fixed.

0.2b1
--------------------------------
Items are now listed and sold in order of rarity, from least rare (gray) to most rare. This will make it easier to buy back something of value that you didn't mean to sell.

0.2b
--------------------------------
Implemented the ability to consider soulbound items you could never use as junk for auto-selling
Refactored original code
Made inventory searching ignore items with no sell cost

0.1
--------------------------------
Initial release
Supports auto-sell of gray items to vendor
Basic config menu implemented