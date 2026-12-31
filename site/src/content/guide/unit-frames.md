---
title: Unit frames
description: Your lifepoints and prayer, your target's lifepoints, the boss you are fighting, and your combat mode.
group: HUD
order: 1
picture: frames
---

Your frame shows your lifepoints over your prayer. The target's shows its name and lifepoints. The boss's takes the place of the game's boss bar. The **Player**, **Target** and **Boss** tabs set each one apart, and **Combat mode** sets the symbols beside your frame.

| Setting | What it does |
| --- | --- |
| Width, Height | Any width from 10 to 4000 pixels and any height from 4 to 2000. |
| Match width | Follows the width of the part it is anchored to, or of any other part you pick, such as your Rotation bar. |
| Prayer bar height | How much of your frame the prayer bar takes. |
| Lifepoints colour | One colour, your combat style's, or a colour that changes with health. |
| Bar texture | A picture from the game over the bar's colour, and how strongly it shows. |
| Border | Rounded, Square, the border of a [theme](/guide/global-settings/#pick-a-theme), the game's own frame, or None. The gear sets its colour and size. |
| Title bar | Whether the name is on a title bar over the frame, while the border is that of a theme. Off puts it back on the lifepoints. |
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

### The kill timer

In a rented boss instance, the game's boss kill timer shows at the right of the boss frame. It takes the game's colours as they change:

| Colour | What it means |
| --- | --- |
| White | You have more than 5 seconds left to beat your personal best, or have none yet. |
| Orange, redder each second | The last 5 seconds before your personal best. |
| Red | You are past your personal best. |

In a fight with a time limit the game counts down instead, orange for the last 30 seconds and red for the last 10.

When you set a new record, the game's text for it shows there too, both in white. The time stays after the boss dies, for as long as the game keeps its own up.

No timer? Turn on **Boss kill timer** in the game's settings, then join a new instance. The game also leaves it out when too many players are in the instance.

The game's timer window is hidden meanwhile, with its hourglass button. Untick **Hide game boss timer** under Visibility to see it as well. If the game puts a **Show Time** button there, the window stays until you press it.

### Move its texts and icons

The name, lifepoints, phase, enrage and timer texts each have a gear on the **Boss** tab. **Position** there has 21 squares, nine on the bar and twelve round it. Texts put on the same square round the bar stack. On the bar, give the phase and enrage a square that the name and lifepoints leave free, as they would cover each other.

With a theme's border the name and the timer go on a title bar over the health. Set **Title bar** to Off to have the name on the health and the timer at its right.

| Setting | What it does |
| --- | --- |
| Icon size, Icon spacing | How big the boss's icons are and how far apart. |
| Icon position | Which square the icons start from, and how many go in a row. |
| Icon background, Icon border | The look of every boss icon. Both start at None, which leaves the icons as the game draws them. |
| Phase text, Enrage text | Turns each on or off, and sets its place, text size and colour. Some bosses show a wave, a mode or a team size there. |
| Timer text | The same for the kill timer. Its **Text colour** starts at Default, the game's colours. Any other keeps the time in that one colour. |
| Icon stacks, Icon order number | The same for the numbers on the icons, inside or outside each icon. The order number also has a background and a border, which make up its box. |

For the phase at the left, the enrage at the right and the icons over the middle, pick the middle square of the left side for **Phase text**, of the right side for **Enrage text** and of the top for **Icon position**.

The game decides which icons show, so you cannot change those.

## Combat mode and auto retaliate

The game's own symbols for both start left of your frame, and move together in edit mode. Hold Shift over them to see their names.

| Symbol | What it means |
| --- | --- |
| Revolution emblem | Revolution. |
| Revolution emblem with an S | Auto Revolution, set to a single target. |
| Revolution emblem with an M | Auto Revolution, set to multiple targets. |
| Crossed swords, no ring | Classic. |
| No mode symbol | Manual. |
| Crossed swords in a gold ring | Auto retaliate is on. |
| One sword in a grey ring | Auto retaliate is off. |

On the **Combat mode** tab, set **Auto retaliate** to **Only while on** to show nothing while it is off, or to **Never**. **Combat mode** turns the mode's symbol off, and **Icon size** and **Icon spacing** set how big both are and how far apart. Give them an **Icon background** and an **Icon border** to have them look like your other icons. The gear beside **Auto Revolution letter** sets the place, size, colour and box of the S or M.

To see which abilities revolution uses, look for the loop on your [cooldown icons](/guide/cooldown-manager/).

## Change colour with health

On your frame, the target's or the target's nameplate, click **Lifepoints colour** and tick **Colour by health**. Then put a colour at each percent you want on two strips, one for the health left and one for the missing health.

## The target's most lifepoints

The game gives that number only for a boss with a boss bar. For any other enemy it shows once RuneUI has seen it at 100%, and until then you get the percent.
