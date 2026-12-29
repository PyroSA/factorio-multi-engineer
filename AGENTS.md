# Agent instructions

## Project

- This is a Factorio 2.1 Space Age mod. Keep runtime code compatible with the Factorio 2.1 Lua API.
- `data.lua` defines prototypes and data-stage changes; `control.lua` implements runtime behavior. Keep code in the appropriate stage.
- Check `Factorio-2.1-cheatsheet.md` before relying on API behavior that is unfamiliar or version-sensitive.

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
