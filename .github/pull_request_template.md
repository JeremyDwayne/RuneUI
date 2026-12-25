## What this changes

## How I tested it

- [ ] `busted`, `luacheck .`, `luac5.4 -p` and `stylua --check main.lua src spec` pass
- [ ] Seen in the game with `prl runeui`, each check listed here and ticked before merging, with a screenshot for anything visible

## Ready to launch

- [ ] Shows only information the player can already see, and never acts for them. For combat information, this is where the game shows it:
- [ ] Meets the moderation rules in `CLAUDE.md`: ids by name, nothing saved about other players, the game's own colours to start, and every game interface put back
- [ ] Settings from the last release and from main still load
- [ ] No meaning carried by colour alone
- [ ] A tick where nothing changed still makes no component writes
- [ ] `CHANGELOG.md` says what changed for players, and the README still matches
- [ ] A change players notice has a changelog entry for runeui.com and Discord, as `CLAUDE.md` describes
