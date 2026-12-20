# Contributing

Bug reports, fixes and ideas are welcome. Open an issue before anything bigger than a small fix, so we can agree on the approach first.

## Two rules

RuneUI has to pass Jagex's plugin moderation, so:

- It only shows what the player can already see or know in the game. It never predicts hidden or future state.
- It never acts for the player. It sends no input, clicks, casts or menu actions.

Hiding or recolouring a game interface is fine as long as turning the option off, reloading or disabling the plugin restores it. Never unhide a game component, or move or resize the click zones of action bars, inventory or equipment.

## Setup

Install Lua 5.4, LuaRocks and [StyLua](https://github.com/JohnnyMorganz/StyLua), then:

```sh
luarocks --local --lua-version 5.4 install busted
luarocks --local --lua-version 5.4 install luacheck
eval "$(luarocks --lua-version 5.4 path)"
```

To try changes in the game, follow the install steps in the README with your clone as the plugin folder and run `prl runeui` in the console after each save.

## Checks

Run all four before opening a pull request. CI runs the same.

```sh
busted
luacheck .
for f in main.lua src/*.lua spec/*.lua spec/support/*.lua; do luac5.4 -p "$f"; done
stylua --check main.lua src spec
```

A bug fix starts with a spec that fails without it.

## How the code fits together

- One module reads the game client and adds RuneUI's entry to a group member's right click menu, and three write to its interfaces. Everything else sees plain tables, so it runs in specs without the game.
- Trackers turn var changes and tick reads into display models. Saved settings load through a small store, which specs replace with a fake.
- Each HUD element, options page and popup is its own module. All of them draw through one set of primitives that skip unchanged writes.
- The catalog of combat buffs and debuffs is data kept by hand, one row per line, which StyLua leaves alone. Data files name every sprite, interface, component and varbit through the client's `id` and `var` tables, never a bare number; `tools/names.lua` regenerates the names specs resolve them with.

Each module's first comment says what it does and how it is used.

## Performance

The plugin runs inside the game's frame, so its cost is the player's frame rate.

- Redraw on the server tick or on the event that changed the data, not every frame.
- Build a component once and hide it when unused: the HUD at load, a cooldown bar as it is added, and a bar or row's tiles and their rarer parts as they are first needed.
- Every plugin on a root layer shares its 4096 component ids, so the options window and edit mode build as they open and are destroyed as they close. Each options page builds on the first visit to its tab.
- Use the game's own button, radio group and check box, one component each, where they fit. Draw a row of similar parts that they cannot, such as colour swatches, on one canvas rather than a component each.
- Write through the primitives that skip unchanged values. A tick where nothing changed makes no writes, and the view specs assert it.
- Animate only a short game state, such as the global cooldown or a queued ability, and stop when it ends. Nothing loops, pulses or fades at rest.

## Release

The submission zip holds only what the client loads: `main.lua` and `plugin.json` at its top level, `src/` and `resources/`. Docs, licence and branding stay in the repository, and what players need goes on the mod.io listing. `tools/build-zip.sh` builds the zip from a git ref and fails if anything else gets in; CI runs it on every pull request and push to main.

To release, set `version` in `plugin.json`, merge, then run this on an up to date main:

```sh
tools/release.sh
```

It tags main with the version and pushes the tag. The release workflow runs the checks, builds the zip, such as `runeui-010.zip` for 0.1.0, and attaches it to a GitHub release.

Upload that zip to mod.io as a new file with the same version, and never delete an earlier file. Moderators review the newest file against the last approved version, so its changelog lists every change since that version. The release notes list changes since the previous tag; when that tag was never approved, list the changes since the last approved one with `gh release view` on each release in between.

## Style

- StyLua formats everything and luacheck catches unused and shadowed names.
- Never carry meaning by colour alone, and keep contrast high: light on very dark. Avoid red against green, green against brown, blue against purple, and light green against yellow. The one exception is the defaults players know from the game: player lifepoints red, target lifepoints green, prayer purple and channels blue, which keep their labels and places as cues.
- Comments say what code does and how it is used, not history.
- Commits are small with an imperative subject. Say how you tested, with a game screenshot for anything visible.

By contributing you agree that your work is released under the MIT licence. Everyone follows the [code of conduct](CODE_OF_CONDUCT.md).
