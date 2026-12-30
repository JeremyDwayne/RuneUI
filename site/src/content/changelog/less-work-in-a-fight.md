---
title: RuneUI does less work in a fight
date: 2026-12-30
stage: main
version: 1.1.0
---

When a lot changed on one game tick, RuneUI drew its bars several times over, and threw a lot away each time. It now draws all of that once and reuses what it has, which leaves more of each frame to the game.

### New

**Less work, less memory**
- Everything that arrives with a game tick is drawn together, once
- The options let go of the list of the game's items as you close them, and read it only on the pages that search it
- Your HUD looks the same, and your settings stay as they are

**Names over players**
- Names show within 30 tiles, one on each tile, so a crowded bank stays readable
- Your group's names show at any distance, and first on a tile they share. Open the game's group window once after you join
- After your group come friends and people in your clan chat or friends chat

**Edit mode and the options**
- Opening the options now ends edit mode, so the two are never on top of each other
- Pick another profile from the ribbon while in edit mode, and the toolbar shows that profile's own grid

### Fixed

- Vulnerability shows its time when you pick your target up to 5 ticks after you throw the bomb
- Picking a picture for an icon, a search for an item that starts with G, such as gold or granite, finds it
- The damage meter starts afresh when you switch to another character
- A debuff on your target keeps the right time after its bar was hidden for a while
- If one of the game's windows cannot be put back when RuneUI stops, all the others still are
