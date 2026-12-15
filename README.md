![RuneUI, a combat HUD for RuneScape 3. The default layout: the player and target frames beside the rotation, with a queued ability bordered in gold, the global cooldown strip over the adrenaline bar, and the cooldown groups, bars and buff and debuff rows around them](https://raw.githubusercontent.com/JeremyDwayne/RuneUI/main/assets/hud.png)

# RuneUI

A combat HUD for RuneScape 3. It draws your frames, bars, cooldowns and buffs in one block below your character, so everything you check mid-fight sits together.

## What it shows

- Player and target frames with name, lifepoints and a prayer bar, in the game's colours to start: your lifepoints red, your target's green and prayer purple, shaded top to bottom.
- The adrenaline bar with two markers you set. With effects that raise the maximum, such as Heightened Senses, it stays full past 100% as the game's bar does and shows the same percent, such as 120%. Rows of residual souls and necrosis stacks show while a Necromancy weapon is worn, and Bloodlust stacks while a melee weapon is. Necrosis comes 2 stacks at a time, so its row shows 6 blocks for 12 stacks. While a familiar is out, two thin bars under them show its lifepoints in red and its special move points in blue, each with its percent. Bars turns either off. After each cast a thin gold strip on the side facing your cooldown icons fills across the 1.8 s global cooldown, so you can see when the next ability will go off.
- A cast bar for channels such as Asphyxiate, blue to start, with a mark for each hit and the same time as the game's own. It is as wide as the adrenaline bar unless you give it its own width.
- Cooldown groups: Major, Rotation, Utility and Defensives. Each icon shows its keybind and seconds left, and Major and Rotation change with your weapon's combat style. The ability you have queued gets a gold border with a light that runs round it once a tick.
- Buff and debuff rows: combat buffs, upkeep buffs, debuffs on you and debuffs on your target. Each icon shows its time or stacks and gets a ring in its last seconds.
- Party frames: a grid with one cell per group member, showing their name, lifepoints in the game's red, shaded with the Bar texture the other bars use, the tag you gave them and the leader's icon. The grid resizes for a duo, a party of 3 to 5, a large group of 6 to 7 and a raid of 8 or more. A cell gets a white border under 30% lifepoints and a dashed one at 0, and dims when its member is out of view. Lifepoints come from the game's group window, so they show only while it is open.
- Group tags: a right click on a member's row in the game's group window, or on their party cell while it stands in for that row, adds **Set role** under the game's own entries. It opens a small picker beside their cell: type a tag of up to 10 characters, or click Base tank, None or one of the tags listed for Amascut, Durzag, Yakamaru, Angel of Death and Vorago. A cell shows as much of a long tag as fits in half its width, with Base tank in gold, and its hover shows the whole tag. A tag lasts until its member leaves the group or RuneUI reloads, and is never saved.
- A group sidebar: the game's group window buttons as a narrow column, in RuneUI's style. It starts on the left edge of the screen and edit mode moves it. Every click lands on the game's own button, Leave Group included. The arrow tab on its edge folds it down to the Leave Group tile and back, or to the tab alone while you are in no group, and the game's group window stays hidden either way. When the group window shares its frame with other windows' tabs, the game shows it with a party cell over each member row's name, lifepoints and bar, and the row's status icon and portrait stay the game's. The cells draw over any window dragged across the group window.
- Game window frames recoloured to match: once turned on from the Windows page, every window's border and background take a colour you pick, blue and dark grey to start, and every window's background can fade, all together or each on its own, such as chat over the world.
- Nameplates: names over players' heads and over every NPC you can attack within 14 tiles, in the game's yellow overhead text to start. A friend, someone in your clan chat or friends chat, and a guest in your clan chat each get the colour you gave that chat in the game's settings, with private chat's colour for a friend, or yellow, orange, blue and pink when RuneUI cannot read it. Names stay off while you are opted into Wilderness PvP.

Hold Shift and hover an icon for its name and description. In the options window, hovering is enough. Every element can be moved, anchored to another and resized. The HUD hides while the world map is open, and can fade or hide out of combat. The party frames and the group sidebar stay at full out of combat.

## Install

RuneUI runs on the RuneScape beta while plugins are in testing, and needs no other plugin.

1. Copy the `runeui` folder into `dev_plugins` next to the beta client: `C:\ProgramData\Jagex\RuneScape-BETA\dev_plugins\runeui` on Windows, or `~/Jagex/RuneScape-BETA/dev_plugins/runeui` on macOS.
2. Open the console with Alt and the key under Esc, then run `prf` and `pon runeui`.

## Options

Open the plugin ribbon, choose RuneUI and press **Options**. Drag the window by its title bar, and press Esc mid-drag to put it back. Until you reload or disable RuneUI, the window opens where you left it, on the page you last had open, scrolled where you left it. At the bottom of the window, **Reset positions** puts every HUD element back in its default place, and **Reset defaults** puts every setting of the profile in use back to its default. Each asks first. The list down the left holds the profile in use and the Manage profiles page, then the RuneUI HUD pages, then the Game interfaces pages. Under **Options**, the **Profile** dropdown switches profile, and the **Out of combat** and **Action bar fading** checkboxes turn out of combat fading and action bar fading on or off in one click, such as while skilling, and keep the rest of your settings for when you turn them back on.

- Style sets fonts, text size and edge, frame colours and sizes, the bar texture, and how the HUD shows out of combat: at full, faded to an opacity you set, or hidden. It comes back at full in combat, while you have a target unless you turn that off, and while the options window or edit mode is open. A preview at the top shows every change.
- Cooldown manager sets each group's icon size, wrapping and direction, and its abilities per combat style. Drag icons to reorder them, press **+** to add one and click one to remove it.
- Buffs sets which row each buff shows in, which debuffs you track, and **Keep up** for buffs you never want to drop. **Find** searches the game's combat buffs and debuffs by name or boss.
- Bars sets the adrenaline markers, bar sizes, which familiar bars show, and the cast bar's colour and font.
- Nameplates turns names over players and names over enemies on or off, each on its own, and sets the names' font, text size, edge and colour. A preview shows an enemy's and a player's name.
- Each colour setting shows a bar in its colour with the colour's name. A click on the bar opens a popup with Default, Combat style or Game, and eight named colours. Drag in its shade square and hue strip for any other colour, or type a hex code and press Enter. A click outside the popup closes it. The HUD shows the colour as you drag, and it saves when you let go. Esc closes the popup and puts back a colour you are dragging. **Before** returns to the colour the setting had when the popup opened, and **Recent** holds your last five custom colours. Combat style follows your weapon's combat style on the unit frames and each ability's style on the cast bar.
- Party sets how the grid fills, by rows or by columns, and which way it grows, and for each group size the cell width and height, the most cells in a row or column and whether your own frame shows. **Party frames** turns the party grid and the group sidebar on or off together. The sidebar leaves out the window's **Show group** and **Show banned list** tabs, so turn it off to reach the banned list. With it on, the party grid and the sidebar stand in for the game's group window while that window is open and has a window frame to itself: the window is not seen, each member row's click area sits under that member's cell and each of the window's buttons under its tile in the sidebar, or only Leave Group while the sidebar is folded. A click, right click or hover on a cell is then one on the game's own row, and clicks beside the cells and the sidebar go through to the world. The unseen window spans only the cells, and reaches the sidebar only while the cursor is on the sidebar's buttons. The grid and the sidebar sit where edit mode puts them. Close the group window and the cells keep their names and tags, show no lifepoints and take no clicks. When another window is tabbed into the group window's frame, RuneUI leaves the window and its tabs shown, covers its member rows with cells, and the sidebar shows only the group's size and Ready state, with no buttons.
- Windows has a **Recolour and fade game windows** checkbox, which puts every window back in the game's own look while off and keeps your colours for when you turn it on again. It sets the colour of every game window's frame and background, with **Game** in the colour popup for the game's own look. **All windows** sets every window's background opacity in steps of 5%, and **Add window** searches the game's windows to give one its own, such as clan chat clear while the rest stay solid. The background and the strip behind the tabs fade, and each tab fades no lower than half, as with the game's own chat transparency. The window's text, icons and border stay solid. The game's chat transparency still applies under RuneUI's.
- Action bars fades the game's action bars, each to its own opacity, with one switch over all of them.
- Hidden interfaces hides the game's own target panel, cast bar and buff bars while RuneUI shows them. All three start hidden.
- Edit mode lets you drag any element, anchor it to another from its **Anchor** button and snap to edges or a grid. Hold Shift to move freely.

Settings save between sessions, in profiles.

## Profiles

A profile holds every setting: the layout, cooldown groups, style, bars, buffs and debuffs, party frames and game window colours. RuneUI starts with one, **Default**, holding its own default layout, which **Reset defaults** puts any profile back to. Pick a profile from the **Profile** dropdown at the top of the options window's page list, or under **Options** on the ribbon, and the HUD redraws from it at once. Each character remembers the profile it last used and picks it again when you log in, so a main and an ironman on one computer each keep their own. A character that has not picked one uses Default.

**Manage profiles**, the first page under the dropdown, lists every profile, and a click on one puts it in use while the page stays open. Under the list, for the profile in use, type a name and press **Rename** or Enter. **New** adds a profile that starts as a copy of the one in use, and **Delete** asks first, then deletes it and goes back to the first profile, Default unless you renamed it, which cannot be deleted. **Export** fills a field with the profile as one line of text: click the field, select all and copy it to send to another player. To use one you were sent, paste it into **Import**, which fills the name field under it with the profile's name. Change the name if you like and press Import. It is added as a new profile and put in use, and a line on the page says when the text is not a RuneUI profile. Learned ability names and recent colours are shared by every profile and never exported.

## What it reads

RuneUI only shows what the game already tells you: your stats, your familiar's lifepoints and special move points, cooldowns and action bars, the game's buff bars and target panel, and ability and effect names from the game's own data. For NPCs it reads the names and positions of those in view, and whether each can be attacked. For other players it reads three things: the names, lifepoints and leader that the game's group window lists for your group, the names and positions of the players in view, and the names on your friends list and in your friends chat and clan chat lists, with the colours you set for those chats. The players in view dim a group member who is not among them and, with names turned on, get their name drawn over their head, coloured when one of those lists holds it. RuneUI saves nothing about other players. To remember each character's profile it saves a hash of your own character's name, never the name itself. Tags are your own notes, kept in memory only until their member leaves the group or RuneUI reloads. A right click on a group member's row gets one entry of RuneUI's own, Set role, which only opens RuneUI's picker. The one addition is a countdown on debuffs you put on your target, timed from the length the ability or spell's own description gives. Each target keeps its countdowns while you look at another, though RuneUI cannot see a debuff renewed on a target you are not looking at. It never sends input, needs no permissions and sends nothing off your computer. Hiding a game interface makes it transparent, and recolouring or fading a window changes only its frame's colour and background opacity. Turning the option off, reloading or disabling RuneUI restores each. The group sidebar makes the group window transparent, sizes it round the party cells and the sidebar, moves its row click areas and buttons and changes which of its parts stop a click, and turning it off or disabling RuneUI puts them back.

## Development

Specs run with busted, linting with luacheck and formatting with StyLua, all on Lua 5.4:

```sh
busted
luacheck .
for f in main.lua src/*.lua spec/*.lua spec/support/*.lua; do luac5.4 -p "$f"; done
stylua --check main.lua src spec
```

Run `prl runeui` in the game console to reload after a change. [CONTRIBUTING.md](CONTRIBUTING.md) explains how the code fits together.

## License

MIT. See [LICENSE](LICENSE).

RuneScape is a trademark of Jagex Ltd. RuneUI is a fan-made plugin, not affiliated with or endorsed by Jagex. The ability and status icons in the mock above are Jagex's, from the [RuneScape Wiki](https://runescape.wiki).
