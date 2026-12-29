# Agent instructions

## Project

- This is a Factorio 2.1 Space Age mod. Keep runtime code compatible with the Factorio 2.1 Lua API.
- `data.lua` defines prototypes, `data-final-fixes.lua` applies late data-stage adjustments (such as the Rail World 3x map-gen preset), and `control.lua` implements runtime behavior. Keep code in the appropriate stage.
- Check `factorio-2.1-cheatsheet.md` before relying on API behavior that is unfamiliar or version-sensitive.

## Key Files

- `info.json`: Mod metadata, version (`0.1.1`), `factorio_version` (`"2.1"`), and dependencies (`base >= 2.1.0`, `space-age >= 2.1.0`).
- `data.lua`: Defines the `me-toggle-switcher` custom input, the `me-linked-crashed-pod` linked-container entity/item, and cargo-pod drop-animation sprites.
- `data-final-fixes.lua`: Builds the `me-rail-world-3x` map-gen preset after other mods finish adding resources (3x richness, 3x technology cost, 1/3 time and pollution evolution).
- `control.lua`: Runtime logic for independent per-planet engineers, instant planet switching, parking/unparking, starting loadout snapshotting/cloning, defense-laser stashing, drop-pod landing animations, linked crashed pods, the `mod_gui` switcher UI, Gleba confirmation dialog, live evolution tooltips, and the `/me-snapshot-loadout` command.
- `locale/en/locale.cfg`: Player-visible strings for controls, GUI labels/tooltips, entities, items, presets, messages, and command help.
- `factorio-2.1-cheatsheet.md`: Factorio 2.1 API, prototype, settings, and Lua library reference for this mod.
- `package.ps1`: Builds `multi-engineer-space-age_<version>.zip` into the Factorio mods folder (auto-collects `info.json`, `*.lua`, `locale/`, `changelog.txt`, and `thumbnail.png`).
- `README.md`: Player-facing feature overview, controls, requirements, and build instructions.
- `changelog.txt`: Release/change history in Factorio changelog format.

## Changes

- Make the smallest change that satisfies the request. Preserve existing behavior outside that scope.
- Keep `README.md` and `changelog.txt` updated with every change: document relevant behavior in the README and record changes under the current mod version in the changelog.
- Trace related event handlers and call sites before changing gameplay behavior, especially force, character, surface, and linked-container handling.
- Do not modify save files, Factorio settings, or files outside this mod directory.
- Do not add dependencies, download tools, or use network access unless explicitly requested.
- Update `locale/en/locale.cfg` when adding or changing player-visible text.
- Do not create commits or run broad cleanup commands.

## Validation

- Run a focused Lua syntax check and validate `info.json` when suitable local tools are already available.
- Do not install tools just for validation. If a suitable validator or Factorio runtime is unavailable, state that limitation rather than claiming the change was tested in-game.
- Keep validation commands read-only and scoped to this mod.
