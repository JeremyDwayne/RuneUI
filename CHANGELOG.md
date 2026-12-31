# Changelog for mod.io

Everything since 1.0.0, the last version Jagex approved. The next release is 1.1.0.

## New for players

### Setup and options

- Guided setup. A new character picks a preset, the HUD scale, colours, a font and a text size, while the HUD behind the window shows each choice on a sample fight. It makes way for a real fight.
- Profiles. Keep several setups, sort them into groups, and start one from Endgame, Leveling, Essentials or Skilling. Each character goes back to the one it last used. Export packs a whole profile into one line of text, which works as a backup, as later versions import it too.
- One options window for everything. Each part of RuneUI has a page with a switch, a preview that says why the part is not on the screen now, and its settings in the same places. Search settings finds any of them by name, and a page too long for the window scrolls.
- Resize the options window. Drag either bottom corner, and its pages rearrange to show 1 to 4 columns of settings. The narrowest lists its pages at the top in place of the sidebar. It starts at 3 columns.
- Apply to, Reset and Reset HUD. Apply to copies the groups of settings you tick to other frames or bars like it. Reset puts them back for one part, and Reset HUD for each part of the HUD you tick.
- HUD scale. One slider, from 50% to 200%, sizes everything RuneUI draws over the game. A new install starts at what fits its game window, such as 135% on a 4K screen. The options window has a slider of its own, beside its X.
- Match width. Any part you can resize can follow the width of another, and a bar of icons sizes its icons to fit.
- Edit mode places every part that is on. That includes one with nothing to show now, such as the familiar's bars. It lists parts that overlap, nudges by one pixel, and has a grid of 4 to 128 pixels. Esc puts back what you are dragging.
- A minimap button opens the options and edit mode. A RuneUI button in the group sidebar opens the party frame options.

### Cooldowns, buffs and bars

- Cooldown bars. Make as many as you want, for any ability, spell, prayer, curse, familiar button or item, each with its keybind. Pick the combat styles and weapons each bar shows with. An ability you have not unlocked stays off the HUD, and the options say what it needs.
- Copy an action bar. Copy action bar, in the Cooldown manager, fills a cooldown bar with what one of your action bars holds, in the same order.
- Buffs and debuffs. Search every combat and skilling buff, debuff and wearable item, and make bars of your own, as icons or as timer bars. A buff you keep up leaves a dashed icon while it is missing, and a border and a flash warn you as it runs out.
- Skilling buffs. The Skilling preset shows porter charges, sprite focus, Croesus and other skilling buffs, and hides the combat parts.
- Settings for each icon. Click one in the preview of its bar to change its picture, name, zoom, background and border, and the place, size and colour of each of its texts. A text can sit outside the icon, where a long name is cut short of the next one's unless you set it to show whole.
- The same icon settings everywhere. Cooldowns, buffs, debuffs, the target nameplate's debuffs, the boss's icons and the combat mode symbols all set their size, spacing, background, border and texts, and how they mark what runs out where something does.
- Running effects on cooldown icons. An icon shows the time and stacks of its buff, or the time its debuff has left on your target. The global cooldown runs over it as it does on the game's action bars, and the icon lights as you press its key.
- Revolution on cooldown icons. A small mark shows each ability Revolution uses for you. In Auto Revolution, an icon goes dark while none of your action bars holds its ability.
- Extra action button timer. The button boss fights such as Kerapac and Vorkath give you shows the seconds until you can use it again, large and in its middle, over the game's swipe. While a buff it gave runs, such as Kerapac's Warp Time, it shows that buff's seconds first, in the colour of running buffs and with a border. Move it inside or outside the button, and size and colour it, on its own tab of the Cooldown manager.
- Resource bars. Adrenaline, the global cooldown, the cast bar, each stack bar and the familiar's bars move, size and turn off alone. There are new stack bars for Death Spark, Soul Reave, Primordial Ice, Bow of the Last Guardian, Essence Corruption, and Deathspore and Wen arrows.

### Frames and nameplates

- Boss frame. It takes the place of the game's boss bar and shows what that does: name, lifepoints, phases, shield, text and icons. The game's kill timer sits beside it.
- Target nameplate. While RuneUI hides the game's target panel, your target has a nameplate with its name, lifepoints and debuffs.
- Names over enemies within 14 tiles. Bosses are larger and in yellow, and go by the short names players use. Right click a name to hide it.
- Names over players within 30 tiles, and one on each tile. Your group's names show at any distance, and first on a tile they share.
- Combat mode. Symbols beside your frame show Revolution, Auto Revolution or Classic, and whether auto retaliate is on.
- Damage meter. It shows your damage per minute or per second and how often you used each ability, and saves the last 50 boss fights of each character. It needs the game's Metrics window open.
- Party frames. Give a member as many role tags as you like. A member who is offline or on another world says so, and each size of group has more settings of its own.
- More for the unit frames. They take almost any size, can empty from either side, and slide to a new value in place of jumping. Colour by health changes the colour of a player, target or party frame as its lifepoints fall.

### Look

- Blue and orange. One of the setup's colour choices, easier to tell apart than red and green with colour blindness.
- Themes. Pick Game windows, Stone and gold, Old school or 2012 combat bar on the Global settings page, and the game's own window frames go around the HUD. Names can go on a title bar, set for all frames or for one. Default is the plain look.
- Borders. Every frame, bar and icon can have a border of its own colour, up to 8 pixels, with square or rounded corners. A frame or a bar can have the border of one of the themes too, picked from the same list, in its own colour and size.
- Bar textures. Lay weathered stone, chainmail or one of 13 other pictures from the game over the colour of your bars, as strongly as you pick. Bars have none until you pick one, and each frame, nameplate and bar that takes one can have its own.
- Opacity on every colour. An icon's background at 0% leaves the bare icon.
- Tooltips look like the game's ability tooltip. The frames, resource bars, cast bar and ammo have one too, while you hold Shift.

### The game's own interface

- Ability book filters. Tick the spells, prayers and abilities you use, and the rest leave the book. Those that stay close up, so you can make the window smaller. Each page of a book has its own filter, and the menu under the book's funnel switches it.
- Window skins keep the colour you pick. 1.0.0 tinted the game's brown, and most colours came out dull. Each window can have its own colours, brightness and opacity, the action bars too, and a colour can follow your combat style.
- Ribbon. Fade or hide the game's ribbon until your mouse is over it, on the Global settings page.
- Faded action bars show in full while you move them. That is while the interface is unlocked or in the game's edit mode. Hovering one can show all of them.
- The game's tooltips stay away over bars you cannot see. That goes for an action bar at 0% and for each of the game's bars that RuneUI hides.

## If you already use RuneUI

- Your settings and places stay, and the guided setup does not open by itself for the character you play first. Reset HUD takes the new look and the new ability lists, for the parts you tick.
- Profiles that show the unit frames get the boss frame, the kill timer and the combat mode symbols. Each turns off on the Unit frames page. Those that show names over players get them over enemies too.
- Target nameplates, Revolution marks, the minimap button and, where the Cooldown manager is on, the extra action button's timer also start on. So does Hide tooltips of hidden bars, on the Global settings page.
- Player debuffs shows more bleeds, boss debuffs and potion cooldowns than before. Hide any you do not want.
- Buffs that run out have a gold border of 1 pixel, where it was white and 2. The time left is large in the middle of an icon, and Duration text moves it.
- Adrenaline markers you never moved go to 25% and 60%. They were at 50% and 100%.
- All windows, when its opacity is below 100%, now reaches the backgrounds of the action bars too.
- Party frames for six players or more fill down before across, and are larger. Sizes and directions you changed stay.
- Lists of abilities you never changed get newer ones, such as Death Skulls and Split Soul. Abilities the game removed, such as Destroy and Unload, are gone from all of them.
- The Hidden interfaces page is gone. Each of its checks is now with the part of RuneUI that takes the interface's place.

## Fixed

### Cooldowns and buffs

- A buff or debuff bar shows all it holds. It stopped at ten.
- Values show as the game's bar has them, such as a percent for the Wise perk. Effects that share a picture each have their own name.
- A running buff no longer leaves the HUD while the game still shows it. One that starts between two ticks shows at once.
- More target debuffs show the time they have left, and their stacks.
- Surge and Escape have a bar for each charge, timed by how long it takes you with your perks. Spectral Scythe and Dismember count only the casts you have unlocked.
- Greater forms of an ability show their own name and icon once you have them.
- Snipe's cooldown no longer shows up to a minute too long after Piercing Shot.
- An ability keeps its icon and keybind when it is used on the same tick as a basic attack. Dismember could turn into Basic Attack.
- The first channel after a reload has its icon and colour on the cast bar.
- Queued, running and ready borders no longer draw over one another.

### Frames, windows and action bars

- The target frame names your target as the game does. It could name another enemy nearby.
- A group member who logs in or teleports beside you no longer stays marked Far.
- An action bar at 0% shows nothing at all. An outline and the glow of an active prayer could stay.
- Mouseover action bars stay while the mouse is on them, also after a click. Clicking a resource bar on a faded one no longer leaves it at full.
- Windows that kept the game's colours take yours, such as Metrics, Combat Options, the Slayer counter, the escape menu and group invites.
- No line of the group window stays behind while party frames hide it. The group sidebar keeps its size as the mouse comes and goes.
- The options free the memory a page used as you leave it. RuneUI held on to a little more with each page you opened, until a reload.
- Every game interface goes back as RuneUI stops, also when putting one of them back fails.
- A sprite, item or interface that a game update removes is left out. One RuneUI cannot run without stops it as it loads, and the log names it.

## What moderators may want to know

### Input and what it reads

- RuneUI sends no input, makes no web requests and needs no permissions. Its right click entries change only its own settings: Set role over a group member, Hide or Show nameplate over an NPC or player, Hide over a buff or debuff on the HUD while Shift is held, the filter's switch and its list over the prayer window's filter button, and Edit mode, the two fading switches and Hide minimap button over the minimap button.
- The README lists all that RuneUI reads. New since 1.0.0 are the names and places of NPCs in view, the backpack, the ability books, skill levels, unlocks and the quests behind them, active prayers and curses, the selected spell, combat mode and auto retaliate, the camera to size names, the ignore list, the boss bar and kill timer, and the Metrics total. It counts the vulnerability bombs in the backpack to tell when you throw one.
- It reads the key you press to light a cooldown icon, and nothing lights while a game window takes the keyboard. It counts the characters in the chat line to tell typing from a keybind, and keeps none of them. A key press or click also has it look for a new buff on the hidden buff bars for about 0.3 seconds, without reading what was clicked.
- It saves nothing about other players. A name hidden with the right click menu is saved for NPCs only. A character's own name is saved as a hash, beside its profile and its boss fights, which hold no date.
- An exported profile is text the player copies and pastes, packed to fit the 9,999 characters of the game's text field. Pasted text is only read as names, texts, numbers and yes or no, never run, and only RuneUI's own settings are kept from it. src/lib/squeeze.lua packs it, and src/settings/profilestring.lua reads it and the longer texts of test builds.

### The game's interfaces

- Everything RuneUI hides, moves or recolours goes back when its option goes off, on a reload and on shutdown. It never unhides anything the game hid.
- The ability book filters move click zones inside the game's own ability books, which are part of powers, so please look at these closely. RuneUI hides the icons the player unticked and moves each that stays, with its lock, border and cooldown, up to close the gap. Each keeps its size, column, category and order, and its click is the game's own. The game puts icons back each time it draws a book, so RuneUI checks one hidden icon a frame. src/game/bookfilter.lua hides them and src/game/bookpack.lua moves them.
- The filter menu under a book's funnel has two rows of RuneUI's own at its foot, which change only its settings. RuneUI makes the menu two rows taller while it is open for a book, and leaves the game's rows and clicks as they are. See src/hud/bookmenu.lua and src/game/dropdown.lua.
- The party cells and the sidebar sit over the game's own member rows and buttons, as in 1.0.0, so every click is on the game's own. At another HUD scale those change size with the cells. The sidebar has no wide Ready button, as its thumb button does the same, and still has no banned list, which turning Party frames off brings back.
- Action bars, inventory, worn equipment and familiar never move. A faded action bar hides its keybinds and item counts, as the client draws both at full.
- The ribbon fades by its alpha alone, once the player picks it. Every button keeps its click zone, and all of it shows as soon as the mouse is over it.
- The layer that holds the game's hover tooltips is hidden while the mouse is over a bar that cannot be seen. The game's text by the cursor still says what a click does.
- Window skins draw thin lines and one flat colour on the frames of the game's windows, under what each holds. They take no clicks.

### Combat information

- The boss frame shows only what the game's boss bar shows at that moment, from the vars and components of that bar and the game's own data for the boss. The numbers on Angel of Death's mages are the order the game gives in their tooltips. Those on Zamorak's runes are the order in which the game's icons lit up. src/data/bossicons.lua names icons that mean something else there than on the player's buff bars.
- The kill timer is the text and colour of the game's own, and shows only while that does. RuneUI hides the window's hourglass button with it, and leaves the window in sight while it has its Show Time button.
- The target nameplate shows what the game's target panel shows, only while RuneUI hides that panel. The time on a debuff is worked out from the player's own cast or throw and how long the debuff lasts.
- The combat mode symbols and Revolution marks show the game's own settings, and the action bar slots the game highlights for Revolution. Every ability it uses has the same mark, and nothing says which comes next.
- Buffs and debuffs show only while the game's own bar has them, or as a missing tile for one the player chose to keep up. src/data/catalog.lua has the combat ones and src/data/skilling.lua the skilling ones, which only the Skilling preset starts with. The name of each comes from the effect the game gives its slot.
- The extra action button's timer is the cooldown of the player's own button, worked out from how far the game's own swipe over it is and how long that button's cooldown is, listed in src/data/extraactions.lua. It shows only while that swipe does. Before it, the button shows the time of the buff it gave the player, the one on the game's own buff bar. Neither says anything about the boss or when to press. RuneUI draws the number over the button and leaves the button and its click alone. See src/hud/extraaction.lua.
- Names over heads leave out an NPC the game keeps off its right click menu, and all of them hide while the player is opted in to Wilderness PvP.
- The guided setup's sample fight is fixed values, and its window says so. It opens by itself only out of combat, and the player's own values are back within a tick of a fight.

### The code

- The borders and title bars of the themes are sprites the game's own windows and action bar use, by name, drawn behind the HUD's parts. src/elements/gameframe.lua lists them.
- src is in folders by layer, which main.lua lists at its top, and CONTRIBUTING.md says how it fits together. The one new image is resources/ring.png, the minimap button's rim, made for RuneUI. The bar textures are pictures the game already has, and src/data/textures.lua lists all 15.
