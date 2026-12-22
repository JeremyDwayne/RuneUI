# RuneUI for agents

RuneUI is a combat HUD plugin for RuneScape 3, written in Lua 5.4 and loaded by the game client. `CONTRIBUTING.md` has the setup, the checks, the code layout and the style rules. This file adds what an agent needs beyond it.

## Priorities

1. Moderation: show only what the player can already know, never act for them, and restore every game interface you change.
2. Frame rate: no steady-tick writes, client reads or per-frame work beyond what the client forces.
3. Game UI practice: tick-driven updates, components built once, no allocation on the hot path, accessible colour, every drag cancellable.
4. Features and polish.

## Working rules

- Done means all four checks pass. Paste their output, not "should pass".
- A bug fix starts with a spec that fails without it.
- Specs prove logic and write counts, not what the client draws. Anything visible is done when it has been seen in the game after `prl runeui`. Say which in-game checks are still open.
- Agree on the look of a visible change with a mockup before building it.
- Build what sits under a dropdown before the dropdown, in its form's `foot` row where it has one. Later components draw on top, so anything built after it covers its open list.
- Keep the README under 600 words, and update it only when a feature in its list changes.
- Comments say what code does and how it is used, never history. Commits are imperative with no AI attribution. No em dashes anywhere.

## How it runs

- `src` is layered, lowest first: `lib`, `data`, `track`, `settings`, `game`, `ui`, `elements`, `hud`, `editmode`, `options`. `CONTRIBUTING.md` says what each holds, and a spec fails when a folder requires one above it.
- `src/game/adapter` reads the client through `pcall` and returns plain tables, and any read can be nil. The rest of `src/game` holds the game interfaces RuneUI hides or restyles, and `src/game/menus` every right click entry. Everything else is pure or draws through primitives that skip unchanged writes.
- `main.lua` wires the events to the parts: `src/hud/combathud`, `buffhud`, `grouphud`, `damagemeter`, `entities` and `abilities`. Var changes feed the trackers and mark the bars for a redraw on the next logic tick, the server tick reads the adapter, the first draw frame after it reads the buff bars and redraws, the draw frame keeps hidden game interfaces hidden, and shutdown restores everything.
- The logic tick moves only what a game state is running: the cast bar, cooldowns and timer bars counting down, the light round a running buff, a flash, a pressed key, and the unit frame, adrenaline and familiar bars for 0.4 s after a change.
- Measured rates: Draw about 30 a second, Logic 50 a second, ServerLogic every 0.6 s, var changes in bursts during combat.
- A steady tick makes zero component writes, and the view, options and edit mode specs assert it. Draw and Logic handlers return before any client call when idle. The few per-frame reads exist because the client rebuilds a hidden interface between ticks, and each is commented where it happens.
- Every plugin on a root layer shares its 4096 dynamic component ids. The HUD on `TOPLEVEL_V2__GAME_AREA` is built at load, with a cooldown bar made as it is added and destroyed as it is deleted. On `TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP` the options window and edit mode hold nothing while closed, and the cells over the group window and the sidebar stay. Names over heads are on `TOPLEVEL_V2__PLUGIN_BUILD_LAYER_BOTTOM`. A create the client refuses gets a stand-in from `draw.new`, so build every component through it, and never pass a constructor straight to `pcall`, which aborts the client.
- Save to PersistentDB when a value changes, never per tick.

## Client behaviour

The client API is thinly documented. `docs/client-notes.md` lists what testing in the game found. Read it before touching game interfaces, hooks or input. For behaviour it does not list, build your best guess straight into RuneUI, with `pcall` around any write the client may refuse, and have the player check it after `prl runeui`. A wrong guess costs one more try, the same as a probe would. Save a throwaway probe plugin for comparing several variants side by side, or for a call that could abort the client or corrupt saved settings. Add what the game confirms to the notes.
