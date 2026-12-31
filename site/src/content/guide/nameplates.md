---
title: Nameplates
description: A health bar over your target, and names over players and enemies.
group: HUD
order: 6
picture: nameplate
---

## Your target

The nameplate over your target shows its name, its health and the debuffs you track. It takes the place of the game's target panel, so it needs **Hide game target panel** on. On a very tall boss, such as the Arch-Glacor, it sits on the boss's body instead of over its head.

**Lifepoints colour** gives the bar one colour, your combat style's, or a colour that [changes with health](/guide/unit-frames/#change-colour-with-health). The target frame's colour is its own setting, so the two can differ.

**Bar texture** lays a picture from the game over the bar's colour.

**Lifepoints text** shows what is left, a percent, or both. The settings of the debuffs start with Icon:

| Setting | What it does |
| --- | --- |
| Icon position | Puts the debuffs over, under or beside the bar. |
| Icons per row, Icon size, Icon spacing | How they fill. |
| Icon background, Icon border, Icon duration bar | How each one looks. |
| Icon expiring border, Icon expiring flash | Marks a debuff about to run out. Both start at None. |
| Icon duration, Icon stacks, Icon name | Turns each text on or off. Its gear sets the place, inside or outside the icon, the size and the colour. |
| Rename debuff, Custom name | Shows once **Icon name** is on. Pick a debuff and type a shorter name for it. |

A name over or under its icon is cut to leave room for one beside it, also while its icon is alone. Untick **Shorten to fit**, behind the gear of **Icon name**, to show it whole. A debuff has one custom name, here and on your Target debuffs bar. Clear it to get the game's name back.

A time or stacks outside the icons, on the side of the health bar, moves the icons away from it. A long name beside them, or a text that one debuff alone has outside, can still reach over it. Give one debuff its own picture, border, time or stacks on the [Buffs and debuffs](/guide/buffs-and-debuffs/) page, and it shows with those here too.

When your target dies, its nameplate and its name go at once, while its body still falls. The game tells RuneUI the lifepoints of your target alone, so an enemy that dies without being your target keeps its name until its body is gone. A boss with a boss bar keeps its name at 0 lifepoints, as some heal from there, and so does any target while the game's target panel is undocked.

To put it over your target, right click the padlock on the game's target panel and pick **Dock Combat Target**. To move it off your target, untick **Hide game target panel** and right click its padlock.

## Names over enemies

Names show over enemies you can attack within 14 tiles, with bosses larger and in yellow. **Abbreviate boss names** uses the short names players do, such as Kerapac.

To hide one, right click the enemy and pick **Hide nameplate**. The **Enemies** tab shows the hidden ones again.

## Names over players

Names show over players within 30 tiles, one name on each tile. When players share a tile, it names a member of your group first, then a friend or someone in your clan chat or friends chat. Your group's names show at any distance, for as far as the game draws players. The game lists your group only while its group window is open, so open that once after you join.

Friends, and players in your clan chat or friends chat, take the colour you gave that chat. The game loads those lists only while they are open, so open each one once after logging in. A player on your ignore list has no name over their head.

Every name hides while you are opted in to Wilderness PvP.
