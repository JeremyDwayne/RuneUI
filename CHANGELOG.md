# Changelog for mod.io

Everything since 1.0.0, the last version Jagex approved. The next release is 1.1.0.

## New for players

- Profiles. Keep several setups, start from Endgame, Leveling or Skilling, and share one as a line of text. Each character goes back to the profile it last used. Manage profiles turns whole parts of RuneUI on or off, and the game's own interface comes back for each part turned off.
- Cooldown bars. As many as you want, from every ability, spell and weapon special with a cooldown. Each bar sets its size, labels, combat style and when it shows. One icon can show the ammo or the magic spell in use, and another Hurricane or Flurry by the hands you wield.
- Settings for each icon. Click one in the Cooldown manager to change its picture, zoom, background, border and name, and to give each of its labels its own place, size and colour or turn it off, whatever the rest of the bar shows.
- Borders and backgrounds for icons. The Border colour's popup also sets how wide the border is, up to 8 pixels, and whether it goes inside the icon or around it. Set the background and border for every cooldown bar, one bar, a buff or debuff row, or a single icon in its settings. Every icon starts with the thin black border it had.
- Opacity on every colour. The popup has a strip and a field for it, so an icon's background at 0% leaves the bare icon. A combat style colour keeps following your weapon at the opacity you set.
- Labels outside an icon. A keybind, count, time or name on a cooldown bar, a buff row or the ammo icon can sit above, below or beside its icon, and one above or below lines up with the icon's left, middle or right. Nothing moves to make room, so a long name can cover what is next to it.
- What an ability still needs. In the Cooldown manager and its search, an ability you have not unlocked is faded with a padlock, and a line says what it needs, such as a level, a codex or a quest. It stays off your HUD until you have it or put it on an action bar.
- Running buffs on cooldown icons, with their time and stacks, and a flash and a moving border when a reset brings an ability back while its buff still runs.
- Resource bars. Adrenaline, global cooldown, cast bar and familiar bars each move, size and turn off alone. Stack bars, such as necrosis, Bloodlust, Death Spark and Deathspore arrows, show with their own combat style as one group. In a new profile every bar follows the width of the icons over it as they change in size or number, the familiar bars that of Defensives, which they sit under, and the rest that of Rotation. In any profile, a Rotation bar of fewer than four icons keeps room for four, so the unit frames beside it sit a little further apart.
- Buffs and debuffs. Search for any combat buff, debuff or wearable item, make bars of your own, and show a row as icons or timer bars. A buff you choose to keep up shows a tile while it is missing. Icons on your own bars have the same options as on the built in ones: the weapons they show with, Keep up and their bar colour.
- Lines and columns. Grow, on cooldown bars, buff and debuff rows, timer bars and party frames, sets the way each fills from its first: right, left, up or down in one line, or in lines that stack a second way, such as Right then up with five icons per row. Icons can also fill both ways from the middle. Bars, rows and frames you already have keep the way they grow.
- Reminders. A gold border and a flash as a kept up buff, a conjure, Bloat, Combust or Vulnerability runs out. The Style page turns both off.
- Target debuffs show stacks and time left. The time is worked out from when you cast and how long the ability says it lasts.
- Names over players and attackable enemies, with bosses larger and in yellow. Turn either kind off, or hide one name from the right click menu.
- A nameplate over your target. While the game's target panel is locked to the target and RuneUI hides it, the game draws no health bar there, so RuneUI draws one: the target's name on the left, the health it has left on the right, and the debuffs you track on it, with the icon size, labels and borders of the Target debuffs row. The debuffs start at its top left. Put them over or under the bar, from its left, centre or right, with one to ten a row and each new row further from the bar. It takes the target frame's colour. Undock the panel into a window of its own and the game's bar comes back in its place. Over your target, on the Nameplates page, picks RuneUI's nameplate, the target's name alone or the game's own panel. It takes the place of Hide default target panel, which was on the Hidden interfaces page. Beside it the page says whether the panel is docked and how to dock it. The page's preview stands your character, a boss, an enemy and your target side by side, each with what your settings show over its head.
- Damage meter, off until turned on, per minute or per second. It reads your own total from the game's Metrics window and saves your last 50 boss fights for each character.
- Party frames with a look for each group size and role tags you set yourself. In a new profile, the frames of a group of up to seven are 120 pixels wide, so long names fit. Tags are never saved or sent. While the group window is open, a member it says is offline shows Offline and one on another world shows that world, such as W204. Hovering an offline member's cell shows the last world the window gives for them. A Raid cell has room for the name alone, so it dims, and hovering it says why.
- Colours that change with health, off until turned on, for the player frame, the target frame and the party frames. Tick Colour by health in the colour's popup, then put a colour at each percent you want on two strips, one for the health left and one for the missing health.
- Combat style as a colour for the frame or the background of the game's windows, so they change colour as you swap weapon. Off until picked on the Windows page.
- Window colours keep their hue. RuneUI darkens the game's brown frame and draws your colour along its edges and over its background, where 1.0.0 tinted the brown and most colours came out dull. The Windows page sets how bright the frame's colour and the background's are, each on its own, starting at 30% and 15%. At 100% the frame shows the colour exactly as you picked it. Windows shown without a frame, such as Metrics in light mode, stay plain, and so does the minimap while it is a circle.
- Reset defaults takes only the modules you tick, such as Party or Positions, back to Endgame, Leveling or Skilling. All start ticked, and the rest of the profile stays as it was.
- The player and target frames take any width from 10 to 4000 and any height from 4 to 2000, where 1.0.0 kept them between 180 and 400 wide and 30 and 80 tall. A name with no room for a whole word is cut short.
- Each of the two can empty its bars from the left and put the percent before the lifepoints, so the target's can mirror the player's.
- Lifepoints text for the target's nameplate: what is left with a percent or out of the most, or either alone. The player and target frames can also show it as 12.2K / 15.6K. The target's most comes from the game's boss bar for the boss it names. For any other enemy it shows once RuneUI has seen it at 100%, and until then the percent shows.
- The options are sorted by the part of the HUD they change. The Style page holds only what the whole HUD shares, on one screen: text, bar shading, out of combat and highlights. The player and target frames have their own page, and the global cooldown swipe is on the Cooldown manager's Look tab.
- A minimap button for the options and edit mode, and a RuneUI button in the group sidebar for the party frame options.
- A keybind on each cooldown icon that lights as you press it.
- In a new profile, a cooldown icon's keybind is at the bottom left, as on the game's action bars, with its count at the top right and the bars of its charges, stacks and running buff along the top. Charge and stack bars, on the Cooldown manager's Labels tab, moves those bars to the top, bottom, left or right for each cooldown bar. A keybind on the same edge sits past the bars, at one spot on every icon. Earlier profiles keep theirs, and Reset defaults with Cooldown bars ticked takes the new ones.
- In a new profile, melee's Rotation runs Rend, Adaptive Strike, Basic Attack, Punish, Fury, Dismember, Assault, then Flurry or Hurricane. Barge is on Utility. On any bar every style shares, it shows only with a melee weapon. Earlier profiles keep their bars.
- In a new profile, hovering one faded action bar shows them all. The switch is at the top of the Action bars page, and earlier profiles keep theirs.
- Edit mode anchors parts to each other, lists parts that overlap, to hide one or all of them while you work, and nudges by one pixel. Click an anchored part to change its side, its spacing or what it is anchored to, all in place. Each window edit mode opens sits beside your click, clear of the parts of the HUD.

## Fixed

- The target frame names your target as the game's own target panel does. It could show the name of another enemy nearby, such as War for a training dummy.
- Surge and Escape show a bar for each charge along the edge of their icon, filling as that charge comes back. There is one bar until you have read the Double Surge or Double Escape codex, and two after. With no charges left the icon shows only the time until the next.
- The seconds on a small cooldown icon move clear of its keybind, on icons of 30 pixels and up.
- The bar along the edge of a cooldown icon draws over the icon's border, which could hide it.
- Surge and Escape time each charge by how long it takes you, 20.4 seconds or 10.2 with the Mobile perk or Shadow's Grace.
- Spectral Scythe and Dismember count only the casts you have unlocked, such as 2/2.
- Sunshine, Death's Swiftness, Concentrated Blast, Chain, Sonic Wave and Ricochet show their greater form's name and icon once you have it, and a tooltip describes the form shown.
- An ability on a cooldown bar keeps its own icon and keybind when its cooldown starts on the same tick as a basic attack. Dismember could turn into Basic Attack until you next used it, and one saved that way is put right as RuneUI loads.
- The game's Metrics window takes your frame colour and opacity, and its graph your window colours and opacity, like every other window. The rows of Metrics cover its background, which keeps the game's colour.
- The Slayer counter, the escape menu, the instance and boss timers, the gravestone timer and group invites take your window colours and opacity, like every other window.
- An action bar closed while it was faded has its window frame put back when RuneUI stops.
- The group sidebar keeps its size as the cursor comes and goes, and the game's tooltips over its buttons stay in one place.

## What moderators may want to know

- RuneUI still sends no input, makes no web requests and needs no permissions. Its right click entries change only RuneUI's own settings.
- It reads the key you press to light a cooldown icon, and the length of what is typed in chat, never the text, to tell typing from a keybind.
- It reads worn gear, the backpack, action bar icons and keybinds, your skill levels, which abilities you have unlocked, whether you have finished the quests that give one, the group window, the friends, ignore and chat lists, and the names and places of players and NPCs in view. The README lists all of it.
- It saves nothing about other players. A character's own name is saved only as a hash. Names you hide with the right click menu are saved for NPCs only.
- As in 1.0.0, the party cells sit over the group window's own member rows, which RuneUI moves under them so every click is the player's own on the game's own row. It moves no part of the action bars, inventory, worn equipment, familiar or powers, and puts the rows back when the party frames are off or RuneUI stops.
- With window colours on, RuneUI draws thin lines and one flat colour on the frames of the game's own windows, under what each window holds. They take no clicks and go when the option is turned off, on a reload and on shutdown.
- The group sidebar no longer has the group window's wide Ready button. The thumb button, which does the same, stays on it with the window's other buttons.
- The nameplate over the target shows only what the game's target panel shows for the same target, its name, health and debuffs, and only while RuneUI hides that panel. The most lifepoints it can be set to show are the game's boss bar's, or what the target panel read at 100%. The Nameplates page's preview draws three of the game's models, the player's own character, General Graardor and a training dummy, and no other player's. It sits where the game has the panel, takes no clicks, and shows nothing about what the target is about to do.
- A saved boss fight holds the time on the game's own clock label, and no date.
- Player names hide in the Wilderness while you are opted in to PvP.
- One new image, resources/ring.png, the minimap button's rim, made for RuneUI.
- The code in src is now in folders by layer, and main.lua lists them at the top.
- A shared profile is text the player copies and pastes. It is packed because a full profile passes the 9,999 characters the game's text field takes, and src/settings/profilestring.lua only ever reads it as data.
