---
title: The HUD stays on your screen
date: 2026-12-31
stage: main
version: 1.1.0
---

Dragged your damage meter into the corner and lost half of it? Nothing in RuneUI can leave the game window anymore.

### Fixed

- Every part of the HUD stops at the edge of the game window when you drag it, with all that is anchored to it
- A part that was already past the edge comes back in when RuneUI loads
- In a smaller game window, or at a larger **HUD scale**, parts move in from the edge. They go back to their place once there is room
- An open window, such as the options or the fight history, comes back in too when you make the game window smaller, and an open list closes
- The RuneUI button stays whole when your minimap is right at the edge of the screen
