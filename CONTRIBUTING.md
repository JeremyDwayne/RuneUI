# Contributing

Bug reports, fixes and ideas are welcome. Open an issue before anything bigger than a small fix, so we can agree on the approach first.

## Two rules

RuneUI has to pass Jagex's plugin moderation, so:

- It only shows what the player can already see or know in the game. It never predicts hidden or future state.
- It never acts for the player. It sends no input, clicks, casts or menu actions.

Hiding or recolouring a game interface is fine as long as turning the option off, reloading or disabling the plugin restores it. Never unhide a game component, or move or resize the click zones of action bars, inventory or equipment. [CLAUDE.md](CLAUDE.md) lists every moderation rule, and what makes a pull request ready to launch.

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
for f in main.lua src/*/*.lua spec/*.lua spec/support/*.lua; do luac5.4 -p "$f"; done
stylua --check main.lua src spec
```

A bug fix starts with a spec that fails without it. `spec/rules_spec.lua` checks the code itself, such as for copied blocks and ids given by number: fix the code when it fails, not the limit.

## How the code fits together

`main.lua` builds the parts of the HUD and passes them the game's events. Everything else is in `src`, one folder per layer. A folder requires only itself and the folders above it in this list, and a spec checks that.

- `lib`: helpers on plain values.
- `data`: game facts kept by hand, such as the combat buffs, one row per line. Data names every sprite, interface, component and varbit through the client's `var` table and its `id` tables as `gameids` reads them, never a bare number, and `tools/names.lua` regenerates the names specs resolve them with.
- `track`: turns var changes and tick reads into what the HUD shows, with no drawing.
- `settings`: everything RuneUI saves, with its defaults, checks and upgrades from earlier versions.
- `game`: the only code that reads the game's state, writes to its interfaces, adds to its right click menu or saves to disk. It returns plain tables, so the rest runs in specs without the game.
- `ui`: drawing and controls. Every component is written through one set of primitives that skip unchanged values.
- `elements`: what the HUD is made of, such as a unit frame, a cooldown bar or a row of buffs, each drawing what it is given.
- `hud`: joins the elements to what they show, and moves them on with the game's events.
- `editmode`: moving, resizing and anchoring the elements.
- `options`: the options window and its pages, and the guided setup a new character gets.

Each module's first comment says what it does and how it is used.

A page of the options is data. A module such as `src/options/framespage` gives its tabs, the parts under each, and each part's rows in the sections Layout, Visibility, Style, Glows and Text. A row says what kind of control it is, its name, its choices or limits, and how to read and save its setting, made with `src/options/rows`. `src/options/pageview` and `src/ui/form` draw them, and Apply to, Reset and the settings search read the same rows, so a new setting's control is one row in one place. `spec/pages_spec.lua` changes every row of every page and checks that it saves and shows, and `spec/partcopy_spec.lua` checks Apply to and Reset.

`src/options` is the largest folder. To find your way in it:

- The window: `options` opens everything, `optionswindow` is the window with its sidebar `modulelist` and its page `pageview`, `windowsize` says how large it is, and `ribbon` is the panel on the plugin ribbon.
- The pages: `pages` lists them, `context` is what each is made from, and each is a file named for it that ends in `page`. The Ammo and Hidden tabs are `ammoparts` and `hiddenlists`.
- Around a page: `tabstrip`, `partheader`, `partlists`, `status` and `sections`, with columns from `grid`. The player picks 1 to 4 of those, so each places what it draws by the width it is given, and `spec/alignment_spec.lua` opens every page and popup at each.
- The previews: `previewstage` holds a file that ends in `preview` or `strip`. `iconstrip` is the one whose icons the player drags, for which `cooldownicons` and `bufficons` say what a bar holds.
- The rows: `rows` makes any, and `textrows`, `timerrows`, `tilelook` and `pictures` the ones several pages share.
- The popups: `rowpopups`, `colourpicker` with its `shades` and `healthstrip`, `copydialog` and `partcopy`, `namedialog`, `optionsdialogs` and `resetwindow`.
- Searching: `finder` is the popup, `search` the matching, and `slotrows`, `itemindex` and `settingsearch` what it lists. `searchbox` is the field that searches the settings.
- The guided setup: `setup` and `setupwindow`.

## Saved settings

`src/settings/settings` loads and saves everything through `src/game/savedata`. A setting is a field with its default and its check, most of them in `src/settings/savedappearance`. A value that is missing or broken reads as the default, so a profile saved before the setting existed loads as it is. To add one:

1. Add the field, under the id of its module in `src/settings/resetmodules`, which Reset HUD puts back. A setting saved under a key of its own goes in that module's `keys`, which is also how a profile and an export know of it.
2. Add its row to a page of the options.

A change to how something already saved is kept also takes one numbered step in `src/settings/savedupgrade`, with a spec. An imported text goes through the same steps, so an old backup still loads.

## Performance

The plugin runs inside the game's frame, so its cost is the player's frame rate.

- Redraw on the first frame after a server tick, or on the event that changed the data, not every frame.
- Leave no garbage on the way: fill a table again rather than build one each tick, and pass a function its arguments rather than build a closure. What Lua throws away comes back as a pause when it is collected.
- Build a component once and hide it when unused: the HUD at load, a cooldown bar as it is added, and a bar or row's tiles and their rarer parts as they are first needed.
- Every plugin on a root layer shares its 4096 component ids, so the options window, the guided setup and edit mode build as they open and are destroyed as they close. The options window builds only the page that shows, and builds its settings again only as one comes, goes or changes kind.
- Use the game's own button, select list and check box, one component each, where they fit. Draw a row of similar parts that they cannot, such as colour swatches, on one canvas rather than a component each.
- Write through the primitives that skip unchanged values. A tick where nothing changed makes no writes, and the view specs assert it.
- Animate only a game state with an end, such as the global cooldown, a queued ability or the light round a running buff, and stop when it ends. Nothing moves at rest.

## Website

[runeui.com](https://runeui.com) is in `site`, built with [Astro](https://astro.build) and pnpm. Its guide is one Markdown page for each page of the options, in `site/src/content/guide`: a pull request that changes how a part is set up changes its page too. The changelog page shows the entries in `site/src/content/changelog`, whose format is in `CLAUDE.md`, then everything in `CHANGELOG.md`, which the front page's list of changes comes from too. A merge that adds an entry posts it to the Discord changelog channel, through the webhook in the `DISCORD_CHANGELOG_WEBHOOK` secret.

```sh
cd site
pnpm install
pnpm dev
pnpm check && pnpm test && pnpm build
```

On each merge to main, Cloudflare runs `pnpm build` in `site` and publishes the result with `npx cf deploy ./dist`. `cloudflare.config.ts` holds the settings.

## Release

The submission zip holds only what the client loads: `main.lua` and `plugin.json` at its top level, `src/` and `resources/`. Docs, licence and branding stay in the repository, and what players need goes on the mod.io listing. `tools/build-zip.sh` builds the zip from a git ref and fails if anything else gets in; CI runs it on every pull request and push to main.

To release, set `version` in `plugin.json`, add the version's changelog entry, such as `site/src/content/changelog/1.1.0.md`, merge, then run this on an up to date main:

```sh
tools/release.sh
```

It tags main with the version and pushes the tag. The release workflow runs the checks, builds the zip, such as `runeui-010.zip` for 0.1.0, and attaches it to a GitHub release. It then has Cloudflare build runeui.com again, through the deploy hook in the `SITE_DEPLOY_HOOK` secret, and posts the version's entry to Discord.

Upload that zip to mod.io as a new file with the same version, and never delete an earlier file. Moderators review the newest file against the last approved version, so its changelog lists every change since that version. `CHANGELOG.md` holds that text, kept current by each pull request. Paste it in. Once the version is approved and in the game's Plugin Hub, open a pull request that moves the file to `site/src/changelog`, named for its version such as `1.1.0.md`, so the site keeps its notes, starts a new one, and adds the entry that says the version is in the live game, such as `site/src/content/changelog/1.1.0-live.md`.

## Style

- StyLua formats everything and luacheck catches unused and shadowed names.
- Never carry meaning by colour alone, and keep contrast high: light on very dark. Avoid red against green, green against brown, blue against purple, and light green against yellow. The one exception is the defaults players know from the game: player lifepoints red, target lifepoints green, prayer purple and channels blue, which keep their labels and places as cues.
- Comments say what code does and how it is used, not history.
- Commits are small with an imperative subject. Say how you tested, with a game screenshot for anything visible.

By contributing you agree that your work is released under the MIT licence. Everyone follows the [code of conduct](CODE_OF_CONDUCT.md).
