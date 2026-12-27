---
title: Names go as your target dies
date: 2026-12-27
stage: main
version: 1.1.0
---

Killed a mage at Zamorak and its name still hangs there while it falls over? The name over your target now goes when it dies, so you can see who is left.

### Fixed

**Nameplates**
- Your target's nameplate and name go as it reaches 0 lifepoints, not when its body is gone
- A boss with a boss bar, such as Araxxor or Zamorak, keeps its name at 0, as some heal from there
- Any other enemy that is still there after 6 seconds gets its name back
- An enemy that dies without being your target keeps its name until its body is gone, as the game does not tell plugins its lifepoints
