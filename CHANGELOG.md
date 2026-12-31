# Changelog for mod.io

Everything since 1.0.0, the last version Jagex approved. The next release is 1.1.0.

## New for players

- Guided setup. A new character picks one of four presets, Endgame, Leveling, Essentials or Skilling, or a Blank HUD, then the HUD's size, colours and font. It ends in edit mode with a tour of five cards.
- Profiles. Keep several, started from a preset, a copy or Blank, and each character goes back to the one it last used. One exports as a line of text, to share or keep as a backup.
- Options window. Rebuilt with search, previews and the same layout on every page. Drag a corner to resize it.
- Preset places. Presets and Reset positions put the HUD around the game windows open, such as the chat and action bars. A new install also starts smaller where they leave little room.
- HUD scale. One slider sizes everything RuneUI draws over the game, from 50% to 200%.
- Cooldown bars. Make as many as you want, where 1.0.0 had seven. They also hold spells, prayers, curses, familiar buttons and items, and can copy an action bar.
- Buff bars. Add your own, as icons or timer bars, for any combat or skilling buff.
- Stack bars. New ones for Death Spark, Soul Reave, Primordial Ice, Bow of the Last Guardian, Essence Corruption, Deathspore and Wen arrows.
- Boss frame. It takes the place of the game's boss bar, with the game's kill timer beside it.
- Nameplates. Your target has one with its lifepoints and debuffs, in a colour you pick, and enemies within 14 tiles show their names.
- Combat mode. Symbols show Revolution and auto retaliate, and a mark shows which abilities Revolution uses.
- Extra action button timer. It shows the seconds until the button can be used again.
- Damage meter. It shows your damage rate and keeps each character's last 50 boss fights. It starts off.
- Ability book filters. Hide the spells, prayers and abilities you never use from the game's books. They start off.
- Themes. Borders, title bars and bar textures made from the game's own sprites. The plain look stays until you pick one.
- Window colours. Each game window can have its own, action bars included, and the ribbon can fade or hide. Both start off.

## Changed

- Names over players show within 30 tiles, one on each tile, where every player in view had one. Your group's show at any distance.
- Familiar bars start off in every preset. A profile you already have keeps them.
- The Hidden interfaces page is gone. Each of its settings is with the part of RuneUI that replaces that interface.
- Your settings carry over. The boss frame, enemy names, target nameplate, combat mode symbols, extra action button timer and minimap button start on, and each can be turned off.

## Fixed

- The HUD could be dragged or pushed past the edge of the game window. Every part now stops there, and stays inside a smaller window.
- Buff and debuff bars stopped at ten icons, and left out percent values.
- A running buff could vanish while the game still showed it.
- Surge and Escape ignored perks that shorten their recharge.
- Snipe's cooldown read too long after Piercing Shot.
- The target frame could name a different enemy nearby.
- Group members could stay marked Far after joining you.
- Action bars faded to 0% left an outline, and active prayers kept their glow.
- Options pages stayed in memory after closing.
- One interface that could not be put back at shutdown could leave others changed.

## What moderators may want to know

- RuneUI still sends no input, makes no web requests and needs no permissions.
- Please check the ability book filters closely. They hide the icons a player unticks and move the rest up to close the gaps, click zones included. Order, size and click stay the game's own. See src/game/bookfilter.lua and src/game/bookpack.lua. RuneUI also adds two rows to the menu under a book's funnel, which change only its own settings.
- The extra action button timer comes from the game's own swipe over the button and a list of cooldown lengths in src/data/extraactions.lua. It shows only while that swipe does. Before it, the button shows the time of a buff it gave the player, from the game's buff bar.
- The boss frame, kill timer and target nameplate show what the game's own versions show, and stand in for them. Time left on target debuffs is worked out from the player's own casts and throws.
- The group window's rows and buttons sit under the party cells and sidebar, as in 1.0.0, so every click is on the game's own.
- The game's hover tooltips are hidden while the mouse is over a bar that cannot be seen.
- New reads: the place and size of open game windows, only as RuneUI places its HUD around them, NPCs in view, backpack, ability books, skill levels, unlocks and quests, active prayers, selected spell, combat mode, auto retaliate, camera, ignore list, boss bar and timer, Metrics damage total and the key pressed. It also counts the characters in the chat line, to tell typing from a keybind, and keeps none of them.
- New saves: names of NPCs the player hid, and boss fights. Characters are told apart by a hash of their name. Nothing about other players is saved.
- An imported profile is only read as settings, never run.
- New right click entries change only RuneUI's settings: hide or show a nameplate, hide a buff, the prayer filter, and shortcuts on the minimap button.
- Names over heads stay off while the player is opted in to Wilderness PvP.
- Every game interface goes back when its option is turned off, on a reload and at shutdown.
- src is now in folders by layer, listed at the top of main.lua, so most files show as new. The one new image is resources/ring.png, made for RuneUI.
