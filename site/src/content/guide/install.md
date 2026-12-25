---
title: Install
description: Install RuneUI on the RuneScape beta client, turn it on, and update it later.
group: Start here
order: 1
---

RuneUI runs on the RuneScape beta client for now, with a live game release planned for January.

## Install the zip

1. Launch the RuneScape beta once, so its folders exist.
2. Download `runeui-<version>.zip` from the [latest release](https://github.com/JeremyDwayne/RuneUI/releases/latest).
3. Open the `dev_plugins` folder, and create it if it isn't there.
   - Windows: paste `C:\ProgramData\Jagex\RuneScape-BETA\dev_plugins` into File Explorer's address bar.
   - macOS: in Finder press Cmd+Shift+G and paste `~/Jagex/RuneScape-BETA/dev_plugins`.
4. Make a folder named `runeui` in it and extract the zip there. `main.lua` and `plugin.json` must be directly inside `runeui`, not in another folder below it.

## Turn it on

Log in to the beta. Press Alt and the key under Esc to open the console, then enter these one at a time:

```
prf
pon runeui
```

`prf` finds new plugins and `pon` turns RuneUI on. Press the same keys to close the console. [Guided setup](/guide/guided-setup/) then opens on its own.

## Update

Delete the files in your `runeui` folder and extract the new zip there. Then enter `prl runeui` in the console. Your profiles and settings stay.

## Get changes before a release

New features reach the `main` branch first and may be rougher. Instead of the zip, clone it inside `dev_plugins`:

```
git clone https://github.com/JeremyDwayne/RuneUI.git runeui
```

To update a clone, run `git pull` in that folder, then `prl runeui` in the console.
