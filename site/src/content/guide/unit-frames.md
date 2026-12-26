---
title: Unit frames
description: Your lifepoints and prayer, your target's lifepoints, and the boss you are fighting.
group: HUD
order: 1
picture: frames
---

Your frame shows your lifepoints over your prayer. The target's shows its name and lifepoints. The boss's takes the place of the game's boss bar. The **Player**, **Target** and **Boss** tabs set each one apart.

| Setting | What it does |
| --- | --- |
| Width, Height | Any width from 10 to 4000 pixels and any height from 4 to 2000. |
| Prayer bar height | How much of your frame the prayer bar takes. |
| Lifepoints colour | One colour, your combat style's, or a colour that changes with health. |
| Icon size | How big the icons under the boss's bar are. |
| Border | The colour, size and corners of the border, the game's own frame, or none. |
| Reverse fill | Empties the bar from the left, so the target's can mirror yours. |
| Name text, Lifepoints text, Prayer text | Turns each on or off, and sets its place, size and format, such as 12.2K / 15.6K or a percent. |

## The boss frame

It starts at the top of the screen, right of the middle, and shows what the game's boss bar does:

- The boss's health in the game's colours, which you cannot change, as some bosses change colour with their phase.
- White marks where the next phases start. They turn grey once the health has passed them.
- A dark red trail behind the health for the damage just dealt.
- Bars for a second boss, or for something else the fight counts, such as Telos's anima.
- The boss's icons with their stacks, and its phase, wave or enrage as text. Hold Shift over an icon to see what it is.

Angel of Death's mages are numbered in the order they died, and Zamorak's runes in the order you charge them. If RuneUI loads with several runes already charged, those have no number.

The game also uses this bar outside of fights, such as for a ritual. The frame shows that too, whatever **Out of combat** is set to.

To see the game's bar as well, untick **Hide game boss bar** under Visibility. Turning the frame off brings it back by itself.

## Change colour with health

On your frame or the target's, click **Lifepoints colour** and tick **Colour by health**. Then put a colour at each percent you want on two strips, one for the health left and one for the missing health.

## The target's most lifepoints

The game gives that number only for a boss with a boss bar. For any other enemy it shows once RuneUI has seen it at 100%, and until then you get the percent.
