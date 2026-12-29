---
title: Hidden windows stay fully hidden
date: 2026-12-29
stage: main
version: 1.1.0
---

A thin line left on screen where nothing should be? With party frames on, a line of the game's group window could stay behind after the rest of it was hidden. Now it goes too.

### Fixed

- The line over the group window's buttons no longer stays on screen while party frames are on
- The same goes for the game's target panel, boss bar, buff bars, debuff bars and cast bar. Anything the game draws on one after RuneUI has hidden it goes within 3 seconds
