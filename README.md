# Multi-Engineer (Space Age)

Available at: [Factorio Mods - Multi-Engineer (Space Age)](https://mods.factorio.com/mod/multi-engineer-space-age)

![Multi-Engineer preview](./thumbnail.webp)

A Factorio 2.1 / Space Age mod that gives every player an independent engineer on each planet.

## Main Features
- **Independent planet engineers:** Each player has a separate engineer for each planet origin (Nauvis, Vulcanus, Gleba, Fulgora, and Aquilo). Engineers stay bound to their character rather than their current surface, so manual travel keeps the same engineer and its origin.
- **Instant switching:** Open the planet switcher with `Ctrl+Alt+E` or the character button on the shortcut bar.
- **Linked crashed pod:** Every planet has a 2x2 linked crashed-pod container with a shared inventory and circuit-network output.

## Secondary Features
- **First-landing pod animation:** New planets use a visible cargo-pod landing sequence.
- **First-landing reveal sweep:** First landings, including the starting planet, reveal the map gradually outward from the landing site, one sector at a time.
- **Automatic parking:** Engineers left behind stay on your force to preserve research bonuses and inventory capacity. They are made indestructible and inoperable, and robot dispatch is disabled; nearby enemies may still approach them.
- **Shared starting loadout:** Your current engineer's gear is copied to new engineers created on other planets.
- **Live evolution tooltip:** Planet buttons show each surface's current evolution factor and each source's share, matching `/evolution`.
- **Planet unlock recovery:** Required planet discovery technologies (and Fulgora's `ice-melting` technology/recipe) are automatically re-enabled after configuration changes, technology effect resets, joins, and respawns.
- **Gleba warning:** Visiting Gleba for the first time requires confirmation because it starts Gleba's independent evolution timer.
- **Safe switching and respawns:** Manual travel never overwrites an existing engineer on the destination. Respawned engineers retain their dead engineer's origin, and failed switches or pod landings restore the previous engineer instead of leaving the player stuck as a spectator.
- **Linked pod recovery:** Player-built linked pods are recognized, failed pod placement retries with a wider search, and the initial linked pod spawns on whichever planet you start on.

## Default 3x Preset

The mod adds a **Default 3x** map preset based on the vanilla Default preset:

- 3x resource richness, including Space Age and modded resources
- 3x technology cost
- 1/3 of Default's time evolution
- 1/3 of Default's pollution evolution
- Enemy expansion disabled

I suggest also increasing diffusion ratio to 4% to keep things interesting, as the pod allows you to keep pollution down quite easily on Nauvis.

## Controls

| Control | Action |
|---|---|
| Ctrl+Alt+E | Toggle the planet switcher |
| Character shortcut button | Toggle the planet switcher |
| `/me-snapshot-loadout` | Save the current engineer's gear as the template for future planets |

The snapshot is mainly a fallback in case the auto-snapshot at game start fails due to other mods, but I'm sure you can find other uses for it as well.

## Requirements

- Factorio 2.1
- Space Age

## Installation

1. Download the mod zip.
2. Place it in your Factorio mods folder.
3. Enable **Multi-Engineer (Space Age)** from the Mods menu.
4. Start or load a game.

## Building the Mod Zip

From the mod directory, run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\package.ps1
```

The script builds `multi-engineer-space-age_<version>.zip` in the Factorio mods folder and includes `thumbnail.png` in the archive.

## Modding Reference

For Factorio 2.1 data lifecycle, runtime, prototype, settings, Lua library, and API delta conventions used while maintaining this mod, see [factorio-2.1-cheatsheet.md](./factorio-2.1-cheatsheet.md).
