---
title: RuneUI does less work in a fight
date: 2026-12-30
stage: main
version: 1.1.0
---

When a lot happened at once, RuneUI drew its bars several times over and threw a lot away between ticks. It now draws them once a tick and reuses what it has, which leaves more of each frame to the game.

### New

**Less work, less memory**
- Bars, buffs and frames are drawn once a game tick, however many things changed in it
- The options let go of the list of the game's items as you close them, and read it only on the pages that search it
- Nothing looks different, and your settings stay as they are

**Edit mode and the options**
- Opening the options now ends edit mode, so the two are never on top of each other
- Pick another profile from the ribbon while in edit mode, and the toolbar shows that profile's own grid

### Fixed

- Picking a picture for an icon, a search for an item that starts with G, such as gold or granite, finds it
- The damage meter starts afresh when you switch to another character
- A debuff on your target keeps the right time after its bar was hidden for a while
- If one of the game's windows cannot be put back when RuneUI stops, all the others still are
