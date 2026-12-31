---
title: Common problems
description: Fixes for a missing HUD, missing icons, timers and names.
group: Help
order: 1
---

## The console says the plugin can't be found

Check that `main.lua` is directly inside `dev_plugins/runeui`. Extracting the zip often makes a second folder, such as `runeui/runeui-110`. Move the files up, then enter `prf` and `pon runeui`.

## The RuneUI button is gone from the minimap

Open RuneUI's panel on the game's ribbon and tick **Minimap button**. Its **Options** button opens the options too.

## Part of the HUD is missing

Open that part's page in the options. The corner of its preview says whether it shows now or why it doesn't, such as "Hidden: not using melee". Check these too:

- The tick beside the part in the list at the left.
- **Out of combat** on the Global settings page, which can hide the HUD between fights.
- [Edit mode](/guide/edit-mode/), which shows every part that is on, also where another covers it.

## Parts of the HUD overlap at the edge of the screen

The HUD is too large for your game window, which keeps every part inside its edges. Lower **HUD scale** on the [Global settings](/guide/global-settings/) page or Interface scaling in the game's settings, or move the parts in edit mode.

## The HUD covers the chat, action bars or backpack

Press **Reset positions** in edit mode, which places every part clear of the game windows you have open. If a window is still covered, lower **HUD scale** and press it again.

## The HUD is too small or too large

Change **HUD scale** on the Global settings page. It sizes the whole HUD at once.

## An ability has no icon

It shows once your character has unlocked it. See [Cooldown manager](/guide/cooldown-manager/).

## The damage meter shows nothing

Open the game's Metrics window and leave it open. The meter reads its numbers from there.

## Friends' names have no colour

Open your friends list and clan list once after logging in. The game loads them only while they are open.

## I want the game's own interface back

Untick that part in the options, or enter `poff runeui` in the console. RuneUI puts back everything it hid, moved or recoloured.

## Something else

Ask in **#help-and-support** or post in **#bug-reports** on the [RuneUI Discord](https://discord.gg/th7NBEgQPZ). Say what you did, what you expected and which version you have.
