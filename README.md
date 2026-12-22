![RuneUI in a fight: player and target frames either side of nine rotation icons, with cooldowns, buffs, debuffs, party frames, nameplates and a damage meter around them](https://raw.githubusercontent.com/JeremyDwayne/RuneUI/main/assets/hud.png)

# RuneUI

A combat HUD plugin for RuneScape 3. It puts your lifepoints, adrenaline, cooldowns, buffs and target in one block under your character.

- Player and target frames, with debuffs and their time left under each
- Adrenaline bar with the global cooldown on it, a cast bar, familiar bars, and stack bars such as necrosis and Bloodlust
- Cooldown bars that change with your combat style and show each ability once you unlock it, with its keybind
- Buff rows, with a reminder for any buff you choose to keep up, such as an overload
- A flash and a gold border when a kept up buff, your conjures, Bloat, Combust or Vulnerability is about to run out
- Party frames for a duo up to a raid, with role tags, and a sidebar in place of the game's group window
- Names over players and enemies
- Damage meter with a history of your boss fights, off until you turn it on
- Colours and opacity for the game's own windows and action bars

You can move, resize, restyle or turn off every part.

## Install

RuneUI needs the RuneScape beta client while plugins are in testing.

1. Download the zip from the [latest release](https://github.com/JeremyDwayne/RuneUI/releases/latest) and extract it to a folder named `runeui`, or clone this repo to one.
2. Put the folder in the beta client's `dev_plugins`:
   - Windows: `C:\ProgramData\Jagex\RuneScape-BETA\dev_plugins\runeui`
   - macOS: `~/Jagex/RuneScape-BETA/dev_plugins/runeui`
3. In the game, open the console with Alt and the key under Esc. Run `prf`, then `pon runeui`.

## Use

Click the RuneUI button on the minimap for the options. Right click it for edit mode, where you drag parts and anchor them to each other. Hold Shift and hover over anything on the HUD to see what it is.

A new install has three profiles. Endgame is in use first, Leveling adds reminders for combat potions, and Skilling hides the combat parts. Export packs a profile into one line of text that another player can import.

## What it reads

RuneUI shows what the game already tells you. It never sends input and sends nothing off your computer.

It reads the names and positions of players and NPCs in view, your group's lifepoints from the game's group window, and your friends, ignore, friends chat and clan chat lists to colour names. It saves nothing about other players. Your settings and last 50 boss fights stay on your computer, and a hash of your character's name keeps each character's fights apart.

Turning an option off, or disabling RuneUI, restores any game interface it hid, moved or recoloured.

## Development

RuneUI is Lua 5.4. [CONTRIBUTING.md](CONTRIBUTING.md) has the setup, the checks and how the code fits together. Run `prl runeui` in the game console to reload after a change.

## License

[MIT](LICENSE). RuneScape is a trademark of Jagex Ltd. RuneUI is a fan-made plugin, not affiliated with or endorsed by Jagex. The game icons in the picture are Jagex's, from the [RuneScape Wiki](https://runescape.wiki).
