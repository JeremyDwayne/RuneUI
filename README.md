![RuneUI in a fight: player and target frames either side of nine rotation icons, with cooldowns, buffs, debuffs, party frames, nameplates and a damage meter around them](https://raw.githubusercontent.com/JeremyDwayne/RuneUI/main/assets/hud.png)

# RuneUI

A combat HUD plugin for RuneScape 3. It puts your lifepoints, adrenaline, cooldowns, buffs and target in one block under your character.

- Player, target and boss frames, with timed debuffs under the first two
- Adrenaline bar with the global cooldown on it, a cast bar, familiar bars, and stack bars such as necrosis and Bloodlust
- Cooldown bars that change with your combat style and show each ability once you unlock it, with its keybind
- Buff rows, with a border and a flash when a buff you choose to keep up, such as an overload, is missing or about to run out
- Party frames for a duo up to a raid, with role tags, and a sidebar in place of the game's group window
- Names over players and enemies, and a nameplate over your target with its health and debuffs
- Damage meter with a history of your boss fights
- Colours and opacity for the game's own windows and action bars

You can move, resize, restyle or turn off every part.

## Install

RuneUI needs the RuneScape beta client while plugins are in testing.

1. Download the zip from the [latest release](https://github.com/JeremyDwayne/RuneUI/releases/latest) and extract it to a folder named `runeui`.
2. Put the folder in the beta client's `dev_plugins`:
   - Windows: `C:\ProgramData\Jagex\RuneScape-BETA\dev_plugins\runeui`
   - macOS: `~/Jagex/RuneScape-BETA/dev_plugins/runeui`
3. In the game, open the console with Alt and the key under Esc. Run `prf`, then `pon runeui`.

## Use

Click the minimap's RuneUI button for the options. Right click it for edit mode, where you drag parts and anchor them to each other. Hold Shift over a frame, bar or icon to see what it is.

Each new character gets a short setup, starting from Endgame, Leveling, Essentials or Skilling. Guided setup in the options reopens it. Export packs a profile into one line of text that another player can import.

## What it reads

RuneUI shows what the game already tells you, and from that works out the time left on your target's debuffs and your damage rates. It never sends input and sends nothing off your computer.

It reads:

- Your lifepoints, prayer, active prayers, adrenaline, combat mode, auto retaliate, cooldowns, buffs, selected spell, skill levels, unlocked abilities and quests, familiar, worn gear, backpack, and your action bars' icons and keybinds
- Your target, its debuffs, the boss bar, the game clock, and your Metrics window damage total
- The names and positions of players and NPCs in view, the camera, your group window, and your friends, ignore and chat lists and chat colours, to place, colour or hide names
- The key you press, to light its cooldown icon, and, to skip typing, your chat line's length and whether a window takes the keys

It saves your settings, the abilities, buffs, debuffs and stack bars you have seen, the NPC names you hid and each character's last 50 boss fights. Characters are kept apart by a hash of their name. It saves nothing about other players.

Turning an option off, or disabling RuneUI, restores any game interface it hid, moved or recoloured.

## Development

RuneUI is Lua 5.4. [CONTRIBUTING.md](CONTRIBUTING.md) has the setup, the checks and how the code fits together.

## License

[MIT](LICENSE). RuneScape is a trademark of Jagex Ltd. RuneUI is a fan-made plugin, not affiliated with or endorsed by Jagex. The game icons in the picture are Jagex's, from the [RuneScape Wiki](https://runescape.wiki).
