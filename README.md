# BagSaver (WoW Forever port)

Keeps your bags clean: sells junk at vendors, and when your bags fill up it finds the least valuable stack to get rid of.

This is a port of **BagSaver by SeTec42** (MoP Classic) to **WoW Forever** (client 1.60.1), with additions. All credit for the original addon goes to SeTec42. See [README.txt](README.txt) for the full feature list and changelog.

## Additions in this port

- Values stacks with Auctionator and [AHledger](https://ahledger.com) prices, weighted by how likely they are to sell.
- Uses AHledger's verdict (auction / vendor / either) and per-category sales-pace settings to decide what to sell.
- Never sells or trashes food, potions, or anything your hunter pet eats (it follows the pet you have out, using Questie's food list). Each has its own toggle under `/bs config`.
- Never sells or trashes other health/mana items, recipes for your professions, or items a quest in your log needs.
- When bags fill while looting, trades your cheapest stack for loot worth more, or leaves the loot. Makes room the same way when you click Trade.
- Trash safety: never trashes greens or better, with a value cap for automatic trashing.

- New characters start with a copy of the settings you last changed on any character.
- Finds your professions by itself. A character who may still pick up a craft is asked once which ones it will learn later, and their recipes are kept too. Reagents are sold like anything else unless you turn on Keep Reagents for Your Professions. Change it with the button under `/bs config`.
- A paladin's Symbols are never sold or trashed.

## Install

Copy this folder into `World of Warcraft\_forever_\Interface\AddOns\BagSaver`.

Optional: AHledger, FairPrice, Auctionator, Baganator.

## Commands

`/bs` (or `/bagsaver`) shows the full list.
