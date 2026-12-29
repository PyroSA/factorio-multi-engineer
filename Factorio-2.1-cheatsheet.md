# Factorio 2.1 (Space Age) Modding Rules — AI Context

**STOP:** This project targets Factorio 2.1. Do NOT write Factorio 1.1 or 2.0 Lua. Follow 2.1 rules strictly. If you are unsure of an exact prototype name, property, or API method, iterate/check `data.raw` or ask instead of guessing.

---

## 1. Runtime Stage (`control.lua`) Breaking Changes

| 1.1 (REMOVED / BROKEN) | 2.1 (USE THIS) | Notes |
| :--- | :--- | :--- |
| `global.foo` | `storage.foo` | `global` was completely renamed to `storage`. |
| `game.entity_prototypes` | `prototypes.entity` | Also `prototypes.item`, `prototypes.recipe`, `prototypes.fluid`, `prototypes.technology`, `prototypes.tile`, `prototypes.surface`, etc. |
| `game.table_to_json()` | `helpers.table_to_json()` | Also `helpers.json_to_table()`, `helpers.encode_string()`, `helpers.write_file()`, `helpers.direction_to_string()`. |
| `game.is_valid_sprite_path()` | `helpers.is_valid_sprite_path()` | Moved off `game` onto `helpers`. |
| `player.game_view_settings` | Still valid, check docs | Check `LuaPlayer.character` validity before accessing character-only props. |
| `entity.get_inventory(defines.inventory.chest)` | Still valid | Always verify `if inv and inv.valid then`. |
| `entity.fluidbox` / `LuaFluidBox` | `LuaEntity` fluid methods | **`LuaFluidBox` and `LuaEntity::fluidbox` are REMOVED in 2.1.** All fluid calls live directly on `LuaEntity` using a `FluidStorageIndex` (`1`..`entity.fluids_count`). |
| `entity.remove_fluid({name = ..., amount = ...})` | `entity.extract_fluid({...})` | Old name-based removal was renamed to `extract_fluid` (returns `FluidAmount`). The new `entity.remove_fluid(index, amount)` targets a storage index and returns `Fluid?`. |
| `entity.set_fluid(index, fluid?)` | `entity.set_fluid(index, fluid)` | Second argument is mandatory in 2.1 and returns `FluidAmount` (not `Fluid`). Use `entity.clear_fluid(index)` / `entity.clear_fluids()` to empty. |
| `settings.player[name]` | `settings.get_player_settings(player)[name]` | `settings.player` does not exist. You can also use `player.mod_settings[name]`. |
| `defines.direction.north` (`0`) | `defines.direction.north` (`0`) | Directions are now **16-way** (0–15) instead of 8-way (0–7). Do NOT hardcode integer offsets like `dir + 2` for 90°; use `dir + 4` or `defines.direction`. |
| `surface.set_tiles()` with `correct_tiles` | `surface.set_tiles(tiles, true)` | The second argument enables tile corrections. Additional arguments control collision removal and events; check the exact API signature before using them. |
| `force.recipes[name].enabled` | Still valid | To read *prototype* defaults, use `prototypes.recipe[name]`. |
| `event.entity` in `on_player_mined_entity` | `event.entity` | Always guard `if not (entity and entity.valid) then return end` at top of handlers. |

### Persistent State & Multiplayer Safety
- Initialize all state in **both** `script.on_init` and `script.on_configuration_changed`.
- In `script.on_configuration_changed`, migrate state and validate every referenced object; configuration changes can add, remove, or reorder mod-dependent data.
- Put reusable event registration and handler setup in `script.on_load` only when it is valid to do so. `on_load` has no access to mutable game state and must not initialize or migrate `storage`.
- Never rely on an earlier `on_init` or `on_configuration_changed` call having run; guard derived tables with `storage.foo = storage.foo or {}`.
- Lua objects in `storage` are serialized as object references, but they can become invalid after removal, prototype changes, or reload; keep only stable IDs or names when possible.
- Prefer `unit_number`, player/force indexes, surface names, and prototype names as stable keys. Do not assume `unit_number == 0` or that an entity remains valid between ticks.
- Verify values read from `storage` against prototypes and object validity before use; old saves may contain missing or removed entries.
- Never cache `LuaEntity`, `LuaSurface`, or `LuaPlayer` objects across ticks without checking `.valid` before use.
- Never store functions, metatables, or `defines.*` references inside `storage`.
- `math.random` **is** deterministic in Factorio (constant seed in data stage; shared map RNG at runtime), but calling it perturbs the sequence shared by core and all mods. Prefer `LuaRandomGenerator` via `game.create_random_generator()` when you need isolated randomness.
- Use `game.print`, `player.print`, or chat events appropriately; do not use `game.print` for logs or hidden debugging.

### Runtime Objects & Events
- Guard every runtime object at the use site:
  ```lua
  local character = player.character
  if not (character and character.valid) then
    return
  end
  ```
- Register runtime handlers with `script.on_event(event_id, handler)`. Combine handlers through a wrapper if one event has to handle several runtime concerns.
- Event data is valid only for the callback; do not store raw event tables or assume optional fields exist. Copy needed names, indexes, positions, and IDs into normal Lua tables if needed.
- Check `script.active_mods["mod-name"]` before using content owned by another mod. The runtime table is the mod presence check; `mods` belongs to the data/settings stages.
- Use `remote.add_interface` / `remote.call` only for intentional inter-mod APIs. Validate remote interface return values and feature availability before relying on them.
- Custom input names are declared with an entry in `data.lua`; consume them with `on_event("input-name", handler)`. Do not confuse custom input names with GUI element names.
- Use `script.raise_event` only when another part of the mod or a third-party API legitimately needs the synthetic event. Normal game events should be handled, not raised manually.
- Lua object booleans are not available consistently; test `.valid` explicitly for LuaEntity, LuaSurface, LuaPlayer, LuaForce, and other LuaObject types.

### Multiplayer & Game State
- All players run the same control Lua and event callbacks; do not put client-only assumptions in runtime code.
- `storage` is shared save state and is synchronized. Per-player state should generally be keyed by `player.index`, not by a LuaPlayer object.
- Avoid state-changing work in read-only events or functions unless that event is designed for changes. Derive transient values and UI state locally.
- Use `game.tick` for scheduling, not wall-clock time. Store a future tick and process it in `on_tick` or `on_nth_tick`.
- Operations that alter the map, inventories, forces, or characters can raise events. Guard against re-entry and event feedback loops.
- Use `for _, player in pairs(game.players) do` for online/character work; `game.players[index]` is useful for stable index lookup.

### GUI
- Create GUI elements with `LuaGuiElement.add` and use `tags` for small stable identifiers or state. Do not store LuaGuiElement objects in `storage`.
- Always validate a GUI element before reading or changing it: `element.valid`. A refresh or close event can invalidate elements between callbacks.
- `on_gui_click` receives `event.element`, `event.player_index`, and `event.button`; handle clicks by a stable element name or tag rather than visual text.
- User-facing GUI text uses LocalisedString values. Keep GUI state in `storage` only when it must survive ticks/frames and survive loading; derive presentation state locally when possible.
- Close handlers should revalidate the player and GUI root. Clearing state in `on_gui_closed` may need to account for confirmation dialogs and nested GUI windows.

### Runtime Global Objects & Key 2.1 APIs
- **Global objects:** `game` (`LuaGameScript`), `script` (`LuaBootstrap`), `rendering` (`LuaRendering`), `remote` (`LuaRemote`), `commands` (`LuaCommandProcessor`), `rcon` (`LuaRCON`), `prototypes` (`LuaPrototypes`), `settings` (`LuaSettings`), `helpers` (`LuaHelpers`), `storage`, `defines`.
- **`helpers` (`LuaHelpers`):** Available globally in **all** stages (settings, prototype, runtime). Common helpers: `table_to_json`, `json_to_table`, `encode_string`, `write_file`, `remove_file`, `is_valid_sprite_path`, `create_profiler`, `direction_to_string`, `recv_udp`.
- **`prototypes` (`LuaPrototypes`):** Read-only runtime access (`prototypes.entity`, `.item`, `.fluid`, `.recipe`, `.technology`, `.quality`, etc.) plus filtered queries like `prototypes.get_entity_filtered(filters)`.
- **`script.feature_flags`:** Runtime dictionary mirroring prototype-stage `feature_flags` (`expansion`, `quality`, `rail_bridges`, `space_travel`, `spoiling`, `freezing`, `segmented_units`, `expansion_shaders`).
- **Fluid API on `LuaEntity` (2.1 overhaul):** Key members include `fluids_count`, `get_fluid(index)`, `set_fluid(index, fluid)`, `add_fluid`, `insert_fluid(fluid)`, `remove_fluid(index, amount)`, `extract_fluid{name, amount, ...}`, `clear_fluid(index)`, `clear_fluids()`, `get_fluid_count(fluid?)`, `get_fluid_filter`, `set_fluid_filter`, `get_fluid_capacity`, `get_fluid_box_prototype`, `get_fluid_box_neighbours`, `fluidbox_neighbours`, `get_fluid_box_pipe_connections`, `get_fluid_segment_id(index)`, and `remove_fluid_segment_fluid(index, amount)`. Check exact signatures before calling.
- **Other 2.1 runtime additions/changes:** `LuaElectricNetwork` / `LuaElectricSubNetwork`, `LuaHeatPipeControlBehavior`, `LuaUndoRedoStack::undo()` / `redo()`, circuit input/output wire color separation (legacy self-subtraction removed), and one-way save/blueprint upgrades from 2.0 to 2.1.

### Lua Environment, Libraries & `require()`
Factorio runs a sandboxed, modified **Lua 5.2.1** environment across all stages:
- **Deterministic standard functions:** `pairs()` / `next()` iterate in deterministic order; `math.random()` is deterministic (shared map RNG at runtime, constant seed in data stage).
- **Removed / restricted:** `io`, `os`, `coroutine`, `loadfile()`, and `dofile()` are inaccessible. `package` and `debug` are restricted/customized (no `package.loadlib`, no external DLL/SO or host paths). Dynamic code loading (`load`/`loadstring`) and manual GC control (`collectgarbage`) are restricted/sandboxed; do not rely on them in runtime scripts.
- **`require()` rules:**
  - Absolute paths start at your mod's root directory; `.` and `..` path traversal are disabled, and files must end in `.lua`.
  - Core `lualib` is automatically on the search path (`local util = require("util")`).
  - Cross-mod requires use double underscores: `require("__mod-name__.file")`.
  - **Cannot** call `require()` inside the console, event handlers, or `remote.call()`.
- **Factorio-provided globals & extensions:**
  - `serpent` (e.g., `serpent.block(tbl)`) for pretty-printing Lua tables; comments are disabled by default for determinism (no memory addresses). Control them via `refcomment` and `tablecomment` (`true`/`false`/`maxlevel`). Cannot inspect internal `LuaObject`s.
  - `table_size(tbl)` → `uint32`: fast C++ count for sparse/dictionary tables (unlike `#tbl`).
  - `log(LocalisedString)`: writes to `factorio-current.log`.
  - `localised_print(LocalisedString)`: writes to `stdout` without polluting the log file (for external tooling).
  - `string.pack`, `string.packsize`, `string.unpack`: backported from Lua 5.4.6 for binary format strings.
  - `util.table.deepcopy` / `table.deepcopy`: provided by `require("util")`, not standard Lua 5.2.

### Inventories & Equipment
- LuaInventory accessors can return `nil` or an inventory that is later invalid. Always check `inventory.valid`.
- Item stack tables use `{name = "...", count = n, quality = "normal"}` in runtime API calls. Quality is significant when inserting or filtering item stacks.
- Equipment grids use `get_contents(quality?)` and `put({name = ..., count = 1, quality = ...})`-style stack forms depending on the API call. Check the exact method before adapting 1.1 code.
- Preserve quality when copying armor, modules, ammo, equipment, or item stacks; omitting `quality` normally means normal quality.
- Linked inventories and container contents can change on another tick or surface. Recheck source and destination inventories immediately before transfer.

---

## 2. Data Stage (`data.lua`, `data-updates.lua`, `data-final-fixes.lua`)

### Critical Rules
- **Prototype-stage global objects:**
  - `data` (`Data`): contains all prototypes in `data.raw`; add new ones via `data:extend({...})`.
  - `mods` (`Mods`): dictionary mapping active mod name → version string.
  - `settings` (`Settings`): read-only access to startup settings (`settings.startup[name].value`).
  - `feature_flags` (`FeatureFlags`): booleans for enabled expansion features (`expansion`, `quality`, `rail_bridges`, `space_travel`, `spoiling`, `freezing`, `segmented_units`, `expansion_shaders`).
  - `helpers` (`LuaHelpers`): utility functions shared across settings, prototype, and runtime stages.
  - `defines`: symbolic constants table.
- **Prototypes vs. Types:** `Prototypes` define game templates (entities, items, recipes, technologies, etc.) registered in `data.raw`; `Types` are reusable nested data structures (e.g., `Position`, `Color`, `AutoplaceSpecification`).
- **NEVER guess internal prototype names** (especially Space Age `autoplace-control`, `resource`, `tile`, `planet`, or `recipe` IDs). Check existence first:
  ```lua
  local proto = data.raw["autoplace-control"]["tungsten-ore"]
  if proto then
    -- safe to mutate
  end
  ```
- When modifying groups of prototypes, iterate over `data.raw[type]` rather than hardcoding lists.
- Prototype files run in an isolated data Lua state. Do not try to access `game`, `storage`, `script`, or runtime Lua classes.
- Use `mods["mod-name"]` in data stage to detect enabled mods. The corresponding runtime check is `script.active_mods["mod-name"]`.
- The load sequence is `data.lua`, `data-updates.lua`, `data-final-fixes.lua` for every enabled mod in dependency/mod-name order. The stages share state during startup, but later stages see changes from earlier mod rounds.
- Settings are loaded before prototypes. In prototype stage use `settings.startup["setting-name"].value`; in control stage use `settings.global["setting-name"].value`, `settings.get_player_settings(player)["setting-name"].value` (or `player.mod_settings["setting-name"].value`), or `settings.startup["setting-name"].value` as applicable.

### Mod Settings (`settings.lua`, `settings-updates.lua`, `settings-final-fixes.lua`)
- **Stage load order:** `settings.lua` → `settings-updates.lua` → `settings-final-fixes.lua` (runs before the prototype stage; prototypes and runtime state are unavailable).
- **Scopes (`setting_type`):**
  - `"startup"`: read in data and control stage via `settings.startup[name].value`; requires restart to change; **must match** between client and server in multiplayer.
  - `"runtime-global"`: control stage only via `settings.global[name].value`; editable live (admins only in multiplayer).
  - `"runtime-per-user"`: control stage only via `settings.get_player_settings(player)[name].value` or `player.mod_settings[name].value`; independent per player. (`per_user` is **not** a valid prototype property.)
- **Setting prototype types:**
  - `bool-setting`: `default_value` (boolean).
  - `int-setting`: signed 64-bit integer; `default_value`, optional `minimum_value`, `maximum_value`, `allowed_values`.
  - `double-setting`: float; `default_value`, optional `minimum_value`, `maximum_value`, `allowed_values`.
  - `string-setting`: `default_value`, optional `allow_blank` (default `false`), `auto_trim` (default `false`), `allowed_values` (renders as dropdown).
  - `color-setting`: `default_value` (Color `{r, g, b, a}`).
- **Common optional properties:** `order`, `localised_name`, `localised_description`, `hidden`, and `forced_value` (only loaded when `hidden = true`; useful for locking a patched setting). A single-entry `allowed_values` array also effectively locks the value.
- **Caching & change events:** Accessing `settings.global` / `get_player_settings` repeatedly can be expensive. If you cache values locally, refresh them in `on_init`, `on_configuration_changed`, **and** `defines.events.on_runtime_mod_setting_changed` (`tick`, `name`, `player_index?`, `setting_type`, `setting`). That event only fires on live changes — never on load, and never for `startup` settings.
- **Localization (`locale/en/locale.cfg`):** `[mod-setting-name]`, `[mod-setting-description]`, `[string-mod-setting]` (`<setting-name>-<value>=...`), and `[string-mod-setting-description]` (`<setting-name>-<value>=...`).
- Use stable setting keys, define migration/fallback behavior if renamed/removed, and never store setting prototypes or tables inside `storage`.

### Data Module Helpers
- Use `table.deepcopy` (from `local util = require("util")`, also `util.table.deepcopy`) for copying prototype tables. Mutate nested tables carefully because modifying a copied prototype may otherwise affect shared fallback data.
- Keep new prototypes in `data:extend({ ... })`; adding directly to `data.raw` may be valid for data updates, but `data:extend` is the normal creation path.
- Reserve exact prototype IDs and names in `info.json` dependencies. Prefix mod-owned names with the mod name to avoid collisions.
- Use existing vanilla or dependency-owned prototypes as templates rather than duplicating large nested sound, icon, or entity tables.

### Prototype Schema Changes (1.1 → 2.1)
- **Recipe `results` & `ingredients`:**
  - `normal` / `expensive` recipe difficulty blocks are **REMOVED**.
  - Single `result` / `result_count` fields are **REMOVED**. Always use `results = {{type = "item", name = "...", amount = 1}}`.
  - Ingredients **MUST** be tables with explicit `type`, `name`, and `amount`:
    ```lua
    ingredients = {
      {type = "item", name = "iron-plate", amount = 5},
      {type = "fluid", name = "water", amount = 10},
    }
    ```
    Shuffled array format `{"iron-plate", 5}` is **REMOVED**.
- **Item/Entity properties:**
  - `flags = {"goes-to-quickbar"}` and similar 1.1 flags are **REMOVED**.
  - `icons` / `icon`: `icon_mipmaps` is largely deprecated/ignored in many contexts; keep `icon_size = 64` explicit when using `icon`.
  - `stack_size` is mandatory on items unless `flags` includes `"only-in-cursor"` / `"spawnable"`.
  - Rails, belts, and elevated rails use updated 2.1 prototype types (`elevated-curved-rail-a`, `elevated-half-diagonal-rail`, etc.).
- **Tech tree (`technology`):**
  - `normal` / `expensive` difficulty blocks are **REMOVED**.
  - `unit.ingredients` still uses `{pack_name, count}` pairs.
  - Space Age adds `research_trigger` as an alternative to `unit` (mutually exclusive—do not define both on the same tech).
- **Sounds:**
  - `working_sound.sound` and `mined_sound` structures changed; copy an existing vanilla/Space Age prototype with `table.deepcopy()` whenever possible instead of building sound tables from scratch.
- **Factorio 2.1-specific prototype changes:**
  - **Recipe categories:** Several compound/catch-all categories were reworked or removed (e.g., `basic-crafting`, `chemistry-or-cryogenics`, `pressing`); recipes now often declare multiple independent categories.
  - **Renamed prototypes:** Some Space Age recipes/prototypes were renamed (e.g., `"molten-iron"` → `"iron-ore-melting"`). Always check `data.raw` instead of assuming 2.0 names.
  - **Quality scaling:** Quality effect values in prototypes were divided by 10 in 2.1 so prototype and runtime values match GUI percentages.

### Migrations
- Put Lua migrations under `migrations/*.lua`; put JSON prototype rename migrations under `migrations/*.json`.
- Migration filenames are sorted lexicographically and are applied by mod/version bookkeeping. Name files with a predictable version prefix, for example `1.2.0.lua`.
- JSON migrations replace prototype names/types and run before Lua migrations. Lua migrations receive `game` but run before the mod's runtime event handlers.
- Use Lua migrations for storage schema changes, old entity-to-new-state cleanup, and migration of item/recipe/technology state.
- Do not assume `on_configuration_changed` replaces migration files. Migrations handle save-version changes, while `on_configuration_changed` initializes and repairs live state after a load.
- Guard migration code for missing mods, surfaces, forces, entities, and removed prototypes.

---

## 3. Space Age (`space-age`) Specific Gotchas

- Always declare `"space-age"` in `info.json` `dependencies` if you reference planets, quality, elevated rails, or Space Age prototypes directly (or use `"? space-age"` for optional compatibility and guard with `if mods["space-age"] then` in data stage / `script.active_mods["space-age"]` in control stage).
- **Quality:** Recipes, items, and entities can have a `quality` (`LuaQualityPrototype` / string name like `"normal"`, `"uncommon"`, `"rare"`, `"epic"`, `"legendary"`). Pass `quality` when matching or inserting stacks if quality matters.
- Quality stack APIs commonly accept `quality = "quality-name"`; pass it explicitly for quality-sensitive inserts and checks.
- Prototype lookup with quality must use the quality-specific API/prototype context. Do not infer entity or item quality from a normal prototype name alone.
- **Surfaces vs. Planets:**
  - Each planet (Nauvis, Vulcanus, Gleba, Fulgora, Aquilo) is a `surface` tied to a `planet` prototype.
  - Space platforms are also surfaces (`surface.platform ~= nil`).
  - Always check `surface.planet` or `surface.platform` before assuming a surface is Nauvis or a walkable planet.
  - Use `game.surfaces[surface_name]` or `game.get_surface(surface_name)`-style lookup depending on the API operation, and verify `surface.valid` before storing or using it.
  - Planet and platform surfaces may have different entity, logistic, and character rules. Do not assume every surface has a character or a planet-owned map.
- **Player Surface Switching:** When a player moves between surfaces (e.g., Remote View vs. physical character travel), `player.physical_surface` may differ from `player.surface`. Use `player.physical_surface` when checking where the player's body is.
- `player.surface` is the surface currently being viewed or controlled, while `player.physical_surface` is the surface containing the player's physical character.
- On surface change events, revalidate the new surface and the player's character because the character may be `nil` during the transition.
- Linked containers and rails belong to surfaces; never store a container reference alone as if it were a cross-surface entity that remains valid forever.

---

## 4. Logging & Quick Verification
- Use `log("message")` (writes to `factorio-current.log`) for data and runtime debugging.
- In `info.json`, set `"factorio_version": "2.1"` for 2.1-targeted mods. `factorio_version` describes compatibility, not the mod's own semantic version.
- This mod targets **Factorio 2.1**. Do not add compatibility fallbacks for older Factorio versions.
- Declare dependencies precisely: `"base >= 2.1.0"`, `"space-age >= 2.1.0"`, `"! incompatible-mod"`, or `"? mod-name"` only where the dependency semantics match the mod.
- Optional dependencies are data-stage guarded with `mods["mod-name"]` and runtime guarded with `script.active_mods["mod-name"]`.
- Keep mod version numbers in three-part form in `info.json`, for example `"0.1.1"`.
- Keep all user-facing strings in `locale/en/locale.cfg` and reference them via `{"section.key"}` LocalisedStrings.
- Add locale keys for settings, GUI labels, tooltips, custom-input descriptions, and chat-visible text. Avoid concatenating LocalisedStrings with Lua strings.
- Keep code and locale names ASCII-stable; use separate locale keys for translated text and do not expose internal prototype IDs to players unless intentional.
- When changing save/runtime behavior, add a migration or safe `on_configuration_changed` repair. Validate state after each code-path change rather than assuming an old save shape.
- Before claiming an API exists, verify it against the exact Factorio 2.1 API docs or `data.raw`; do not mix 1.1-only prototype fields into 2.1 definitions.