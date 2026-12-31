# RuneUI for agents

RuneUI is a combat HUD plugin for RuneScape 3, written in Lua 5.4 and loaded by the game client. `CONTRIBUTING.md` has the setup, the checks, the code layout and the style rules: read it before writing code. This file adds what an agent needs beyond it.

## Priorities

1. Moderation: show only what the player can already know, never act for them, and restore every game interface you change.
2. Frame rate: no steady-tick writes, client reads or per-frame work beyond what the client forces.
3. Game UI practice: tick-driven updates, components built once, no allocation on the hot path, accessible colour, every drag cancellable.
4. Features and polish.

## Ready to launch

Open a pull request only when the owner tells you to for that work. When the work is done, push its branch, say what is ready and what is left to check in the game, and wait.

Every pull request can go live the day it merges. Jagex's moderators read all of the code against the last approved version, and reject what breaks a rule or is hard to follow. There is no cleanup pass later, so a pull request is ready when:

- All four checks pass, with their output pasted. "Should pass" is not a result.
- Its whole diff has had a review for bugs, frame cost and the moderation rules below, and what that confirmed is fixed.
- Everything visible has been seen in the game after `prl runeui`. Specs prove logic and write counts, not what the client draws. An agent cannot do this, so list the open checks in the pull request and leave it unmerged until the owner ticks them.
- Settings saved by the last release and by main load as they did, unless the change says otherwise. A change to what is saved takes one numbered step in `src/settings/savedupgrade`, with a spec. Settle the format before merging, since each merged one needs a step of its own.
- Players keep exports as backups, so text exported since 1.1.0 must import into every later version, which `spec/backup_spec.lua` checks.
- `CHANGELOG.md` says what changed for players, and what a moderator would ask about. A change players notice also has a changelog entry, described below. The README changes only when a feature in its list does, and stays under 600 words. The guide page in `site/src/content/guide` matches what a player now sees and sets.
- Nothing is left over: no dead code, copied blocks, debug logs, unused settings or half a feature.

## Changelog entries

runeui.com shows each file in `site/src/content/changelog`, and merging a new one posts it to the Discord changelog channel. A pull request that changes something players notice adds one, named for the change. `CHANGELOG.md` is separate: it lists everything since the last approved version, for Jagex's moderators.

```md
---
title: Scale the whole HUD with one slider
date: 2026-12-25
stage: main
version: 1.1.0
---

RuneUI too small on your 4K screen, or too big on your laptop? You no longer have to resize every frame, bar and icon by hand.

### New

**HUD scale**
- Makes everything RuneUI draws over the game larger or smaller together, from 50% to 200%
- Find it in Global settings, under Layout

### Fixed

- Parts at the edge of the screen now stay there when you resize the game window
```

`stage` says how official the change is, and `version` the version it comes out with:

| Stage | Meaning | File | Title | Posted |
| --- | --- | --- | --- | --- |
| `main` | Merged, for testing on the beta client. Not a release | `hud-scale.md` | What the player can now do | On merge |
| `release` | An official release on GitHub, not in the live game | `1.1.0.md` | RuneUI 1.1.0 is out | When `tools/release.sh` has published it |
| `live` | Published on mod.io, so in the live game's Plugin Hub | `1.1.0-live.md` | RuneUI 1.1.0 is in the live game | On merge |

- The site and the post add the stage, how to get the change, the link and the emoji. Leave them out of the entry, and never write in a `main` entry that the change is released or out.
- Add a `release` entry only in the pull request for that release, and a `live` one only once the owner says the version is published on mod.io. Each sums up what is new since the last of its stage, with the biggest changes first.
- Open with one or two sentences on what it solves for a player. Then use New and Fixed, the only headings, with a bold name for each feature and up to five short bullets that say what it does, where to find it and what an earlier setup keeps.
- The whole post fits in Discord's 2000 characters, which the site's tests check. `node site/scripts/announce.ts <entry> | jq -r .content` shows it.
- A merged entry is not posted again, so only correct mistakes in it. A later change gets an entry of its own.

## Moderation rules

Each comes from Jagex's plugin rules or from their review of an earlier version. When a request comes near one, say so and ask before building it.

Never:

- Send input or an action to the game, or add a right click entry that does. RuneUI's entries change only its own settings.
- Show what the player could not already see or know: a coming attack, a timer for a mechanic the game does not time, a safe spot, hidden state, which player an NPC is targeting, or more about a player in PvP. For combat information, name in the pull request where the game shows it.
- Recommend an ability, a prayer or a place to stand. Showing that a buff the player chose to keep up is running out is fine, and telling them what to press is not.
- Unhide a game component, or move, resize or detach the click zones of action bars, inventory, worn equipment, familiar, powers or anything 3D. Exception: the ability book filters move the icons that stay closer together.
- Save, send or export anything about another player, including a key made from their name.
- Name anything to do with purchases, Treasure Hunter, subscriptions, banking or account security, even to read a harmless value from it.
- Add a permission, a web request, a bundled image or a client global to `.luacheckrc` without asking first. Each gets a closer review.
- Copy another plugin's code, or read its source without its author's permission.

Always:

- Name every sprite, item, interface, component, struct and varbit through the client's tables, never by number, and read a varbit by its own name, not as a mask on its base var. The client gives -1 for an id it has no name for, so take `id` from `src/data/gameids`, where that reads nil.
- Expect a name to go missing after a game update. One the plugin cannot run without stops it at load through `interfaces.missing`, and any other is left out through `src/data/ids`.
- Keep `src/data` to what the HUD shows. A list of everything in the game is rejected, and so are event entries. Skilling buffs and debuffs go in `src/data/skilling`, and each has a place in the Skilling preset.
- Start new players on the game's own colours: their lifepoints red, the target's green, prayer purple, channels blue. Adrenaline goes past 100% as the game's does.
- Put a game interface back when its option goes off, on a reload and on shutdown. Hiding one hides nothing tabbed with it and no control the player needs, such as Leave Group.
- Open tooltips over the game only while Shift is held, and let clicks through. Show stack bars only with their own combat style.
- Use the game's words in the code and in anything a player reads: buffs and debuffs, never auras.
- Use the client's `clamp`, `lerp` and `random` over a helper.

## Writing code here

- A change is made in one place. Before writing a helper, control, list or settings row, look for the one that exists: `src/ui` for drawing, `form`, `popup`, `picklist` and `rowlist`, `src/ui/grab` for anything the mouse holds, `src/ui/scrollbar` for anything that scrolls and `src/ui/scrollview` for a page of controls that does, `src/options/rows` for the options' settings, `src/settings/fields` for reading saved values, `src/data/buffrows` for the buff rows, `src/settings/bardefs` for the resource bars, `src/game/menus` for right click entries, and `src/lib/util`.
- Subscribe to a component of RuneUI's own with `draw.on` and destroy it with `draw.destroy` or `draw.drop`. The client keeps the callbacks of a destroyed component, and those let go of all the callbacks hold. Never call `Unsubscribe` on one, which can close the game.
- The second use of a block moves it to a shared module in the same pull request, in the lowest layer both can require.
- A module does one job, which its first comment says along with how to use it. Split a function before it passes about 300 lines.
- Write for a moderator who has never seen the plugin: plain names, short functions, and a comment where the client forces something odd, in game terms.
- `spec/rules_spec.lua` and `spec/layers_spec.lua` fail on off-limits names, bare ids, components built, subscribed to or destroyed outside `src/ui/draw`, canvases drawn on outside `src/ui/paint`, presses held outside `src/ui/grab`, scrolling outside `src/ui/scrollbar`, unused functions, copied blocks, long functions and comments, and a folder that requires one above it. Fix the code, and never raise a limit or add an exception to pass. When a review finds a mistake a spec could catch, add it there.
- A bug fix starts with a spec that fails without it, and fixes the same mistake wherever else it is.
- When the game shows a fault the specs passed, first make `spec/support` behave as the client did, so a spec fails, then fix the code.
- Agree on the look of a visible change with a mockup before building it.
- Build what sits under a dropdown before the dropdown, as `src/ui/form` does for a page's rows. Later components draw on top, so anything built after it covers its open list.
- Comments say what code does and how it is used, never history. Commits are imperative with no AI attribution. No em dashes anywhere.

## How it runs

- `src` is layered, lowest first: `lib`, `data`, `track`, `settings`, `game`, `ui`, `elements`, `hud`, `editmode`, `options`. `CONTRIBUTING.md` says what each holds, and a spec fails when a folder requires one above it.
- `src/game/adapter` reads the client through `pcall` and returns plain tables, and any read can be nil. The rest of `src/game` holds the game interfaces RuneUI hides or restyles, and `src/game/menus` every right click entry. `src/game/savedata` is all that saves. Everything else is pure or draws through primitives that skip unchanged writes.
- `main.lua` wires the events to the parts: `src/hud/combathud`, `buffhud`, `grouphud`, `damagemeter`, `entities`, `targetplate`, `extraaction` and `abilities`. Var changes feed the trackers and mark the bars for a redraw on the next logic tick, the server tick moves the trackers on, the first draw frame after it reads the adapter and redraws all of it once, with any change since the tick, a slot of a hidden buff bar that fills later in the tick is read on the next logic tick, the icons of the game's boss bar 0.2 s after the tick, by when it has filled them, its kill timer every 0.2 s while it shows one, the draw frame keeps hidden game interfaces hidden, and shutdown restores everything.
- The logic tick moves only what a game state is running: the cast bar, cooldowns and timer bars counting down, the light round a running buff, a flash, a pressed key, and the unit frame, target nameplate, adrenaline and familiar bars for 0.4 s after a change. It also keeps the filter menu of an ability book as tall as RuneUI's rows in it need while that is open.
- Measured rates: Draw about 30 a second, Logic 50 a second, ServerLogic every 0.6 s, var changes in bursts during combat.
- A steady tick makes zero component writes, and the view, options and edit mode specs assert it. Draw and Logic handlers return before any client call when idle. The few per-frame reads exist because the client rebuilds a hidden interface between ticks, and each is commented where it happens.
- Every plugin on a root layer shares its 4096 dynamic component ids. The HUD on `TOPLEVEL_V2__GAME_AREA` is built at load, with a cooldown bar made as it is added and destroyed as it is deleted. On `TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP` the options window, the guided setup and edit mode hold nothing while closed, and the cells over the group window, the sidebar and the time on the extra action button stay. Names over heads and the target's nameplate are on `TOPLEVEL_V2__PLUGIN_BUILD_LAYER_BOTTOM`. A create the client refuses gets a stand-in from `draw.new`, so build every component through it, and never pass a constructor straight to `pcall`, which aborts the client.
- The HUD and the options window are written for 100% and draw at a scale of their own. Every place and size is in units, which `src/ui/draw` and `src/ui/paint` turn into whole pixels by the scale of the layer a component is built on. Give a border or line its width with `draw.px`, and take a game component's or the screen's size through `draw`, in the units of the component it is for.
- Save to PersistentDB when a value changes, never per tick.

## Client behaviour

The client API is thinly documented. `docs/client-notes.md` lists what testing in the game found. Read it before touching game interfaces, hooks or input. For behaviour it does not list, build your best guess straight into RuneUI, with `pcall` around any write the client may refuse, and have the player check it after `prl runeui`. A wrong guess costs one more try, the same as a probe would. Save a throwaway probe plugin for comparing several variants side by side, or for a call that could abort the client or corrupt saved settings. Add what the game confirms to the notes.
