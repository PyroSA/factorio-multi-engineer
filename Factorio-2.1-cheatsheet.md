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
| `settings.player[name]` | `settings.get_player_settings(player)[name]` | `settings.player` does not exist. You can also use `player.mod_settings[name]`; `settings.player_default` holds map defaults for future joiners. Each entry is a `ModSetting` table: read `.value`, write your own runtime setting via `= {value = ...}`. |
| `defines.direction.north` (`0`) | `defines.direction.north` (`0`) | Directions are now **16-way** (0–15) instead of 8-way (0–7). Do NOT hardcode integer offsets like `dir + 2` for 90°; use `dir + 4` or `defines.direction`. |
| `surface.set_tiles()` with `correct_tiles` | `surface.set_tiles(tiles, correct_tiles?, remove_colliding_entities?, remove_colliding_decoratives?, raise_event?, player?, undo_index?)` | `correct_tiles`, `remove_colliding_entities`, and `remove_colliding_decoratives` **default to `true`** (pass `false` to disable). `remove_colliding_entities` also accepts `"abort_on_collision"`; `raise_event` defaults to `false` (raises `script_raised_set_tiles`). |
| `force.recipes[name].enabled` | Still valid | To read *prototype* defaults, use `prototypes.recipe[name]`. |
| `event.entity` in `on_player_mined_entity` | `event.entity` | Always guard `if not (entity and entity.valid) then return end` at top of handlers. |

### Persistent State & Multiplayer Safety
- **Save-startup lifecycle (see §5.1):** `control.lua` runs first in a fresh Lua state (register events/commands/remote interfaces; no `game`/`rendering`; `storage` is not restored yet). Save startup then runs `on_init` only for a new save or newly added mod, migrations, `on_load` only for mods already in the save (including multiplayer joins), and `on_configuration_changed` for all mods if configuration changed.
- Initialize state in **both** `script.on_init` and `script.on_configuration_changed`; guard derived tables with `storage.foo = storage.foo or {}`. Do not initialize `storage` in the `control.lua` main chunk. For a newly added mod, `on_init` runs before migrations and `on_load` does not run; for an existing save, migrations run before `on_load`.
- `on_configuration_changed` fires for all mods if the game/mod version changed, a mod was added/removed, a startup setting changed, prototypes were added/removed, or a migration was applied. Event fields: `old_version?`, `new_version?`, `mod_changes`, `mod_startup_settings_changed`, `migration_applied`, `migrations` (per-IDType map of old name → new name; `""` = removed). Validate every referenced object and migrate state here.
- **`on_load` is restricted:** `game` is unavailable; `storage` is restored just before `on_load` and is **read-only** (writing errors). Only valid uses: (1) re-setup metatables not registered with `script.register_metatable`, (2) re-setup conditional event handlers, (3) create local references to `storage`. No events are raised for a mod until its `on_load` finishes.
- **Clients joining a running multiplayer game:** only the `control.lua` and `on_load` steps run (migrations and `on_configuration_changed` already ran on the server). Event registrations must match the host, especially conditional registrations.
- **`storage` serialization rules (official):** per-mod table, persisted across saves; circular references are handled. Storable: `nil`, strings, numbers, booleans, tables (with limits below), and references to Factorio LuaObjects. **Functions throw an error when saving.** Metatables themselves are not saved: metatables registered via `script.register_metatable(name, metatable)` are recorded by name and relinked on load (name unique per mod; cannot be called in the console, event handlers, or `remote.call`); all other metatables are stripped and tables become plain tables.
- **Never store `LuaCustomTable`s in `storage`** (e.g., `game.players`, `game.forces`, `game.surfaces`, `prototypes.entity`, `settings.global`, filtered prototype queries): they are lazily evaluated, cannot be serialized, and make the save fail. Iterate them with `pairs` only (`ipairs` does not work); the `#` length operator works; `table_size()` does not work on them.
- Never rely on an earlier `on_init` or `on_configuration_changed` call having run; guard derived tables.
- Keep Lua objects in `storage` only as references and revalidate `.valid`; they can become invalid after removal, prototype changes, or reload. Prefer stable `unit_number`s, player/force indexes, surface names, and prototype names as keys. Do not assume `unit_number == 0` or that an entity remains valid between ticks.
- Never cache `LuaEntity`, `LuaSurface`, `LuaPlayer`, `LuaGuiElement`, or other LuaObjects across ticks without checking `.valid` before use. Never store raw event tables.
- Verify values read from `storage` against prototypes and object validity before use; old saves may contain missing or removed entries.
- `math.random()` is deterministic: constant seed in the data stage; at runtime it uses the map's global RNG shared by core and all mods (calling it perturbs that shared sequence), and cannot be called outside event handlers or during loading; non-integer arguments are floored. `math.randomseed()` is a no-op. For isolated, seedable randomness use `LuaRandomGenerator` from `game.create_random_generator()`: call `gen()` for `[0, 1)`, `gen(n)` for `[1, n]`, or `gen(lower, upper)` for `[lower, upper]`; `gen.re_seed(seed)` reseeds it (seeds `0..341` produce the same results); its state is saved/loaded with the game.
- Use `game.print`, `player.print`, or chat events appropriately; do not use `game.print` for logs or hidden debugging.

### Runtime Objects & Events
- Guard every runtime object at the use site:
  ```lua
  local character = player.character
  if not (character and character.valid) then
    return
  end
  ```
- Register runtime handlers with `script.on_event(event, handler, filters?)`. `event` can be an event ID, an array of event IDs, or a custom input name. Each mod can only register **once per event**: a later registration overwrites the previous handler and filters. `filters` only works for a single event, and filter arrays cannot mix filter types. Use `script.set_event_filter(event, filters?)` / `get_event_filter(event)` (filters must be set after registration or they are overwritten).
- Event data (`EventData`) always has `name` and `tick`, plus event-specific fields and optional `mod_name` when raised via `script.raise_event`; it is valid only for the callback. Copy needed names, indexes, positions, and IDs into normal Lua tables; do not store event tables.
- `script.on_nth_tick(tick | array | nil, handler)` also runs on tick 0; its event contains `tick` and `nth_tick`. `script.on_event(defines.events.on_tick, ...)` runs every tick.
- `script.register_on_object_destroyed(object)` returns `(registration_number, useful_id, target_type)`; `on_object_destroyed` fires once at the end of the current or next tick, is global across mods, and returns the same registration number for duplicate registrations. `script.new_notification_queue()` (2.1) returns a `LuaNotificationQueue` that queues invalidations for `poll()`/`poll_all()` instead of raising events.
- `CustomEventPrototype` (`type = "custom-event"`, unique `name`) defines a custom event in the data stage; custom events share the namespace with custom inputs and built-in events. Subscribe/raise them by name. `script.generate_event_name()` returns a new unnamed event ID; `script.get_event_name(event)` (2.1) maps an event ID to its name; `script.get_event_order()` returns the deterministic mod event-order string.
- Check `script.active_mods["mod-name"]` before using content owned by another mod (it maps each active mod name → version string). The runtime table is the mod presence check; `mods` belongs to settings/data stages. `script.mod_name` and `script.level` provide context for the current environment/scenario.
- Use `remote.add_interface` / `remote.call` only for intentional inter-mod APIs. `remote.call()` passes **copies** of arguments (metatables are not retained; references to LuaObjects stay intact; functions cannot be passed); `remote.add_interface` throws on a duplicate interface name; `require()` and `script.register_metatable()` cannot be called during `remote.call()`. Validate interface return values and feature availability before relying on them.
- Custom input names are declared with an entry in `data.lua`; consume them with `script.on_event("input-name", handler)`. Do not confuse custom input names with GUI element names.
- `commands.add_command(name, help, callback)` registers a custom console command (duplicate/built-in names throw); the callback receives `{tick, player_index?, parameter?}`. Event subscriptions and custom commands do not persist through save/load—register them in `control.lua`.
- Use `script.raise_event` only when another part of the mod or a third-party API legitimately needs the synthetic event. Normal game events should be handled, not raised manually.
- Lua object booleans are not available consistently; test `.valid` explicitly for LuaEntity, LuaSurface, LuaPlayer, LuaForce, and other LuaObject types.

### Multiplayer & Game State
- All players run the same control Lua and event callbacks; do not put client-only assumptions in runtime code.
- Mod load order is dependency-chain depth first, then natural sort of internal names; events are delivered in that order. `script.get_event_order()` returns the mod event order.
- `storage` is shared save state and is synchronized. Per-player state should generally be keyed by `player.index`, not by a LuaPlayer object.
- Avoid state-changing work in read-only events or functions unless that event is designed for changes. Derive transient values and UI state locally.
- Use `game.tick` for scheduling, not wall-clock time. Store a future tick and process it in `on_tick` or `on_nth_tick`.
- Operations that alter the map, inventories, forces, or characters can raise events. Guard against re-entry and event feedback loops.
- Use `for _, player in pairs(game.players) do` for online/character work (`game.players` is a `LuaCustomTable`; `pairs` only, not `ipairs`); `game.players[index]` is useful for stable index lookup.

### GUI
- Create GUI elements with `LuaGuiElement.add` and use `element.tags` or the 2.1 named-tag helpers `get_tag(name)`, `set_tag(name, value)`, `remove_tag(name)`, `get_tag_names()` for small stable identifiers/state. Do not store LuaGuiElement objects in `storage`.
- Always validate a GUI element before reading or changing it: `element.valid`. A refresh or close event can invalidate elements between callbacks.
- `on_gui_click` receives `event.element`, `event.player_index`, `event.button`, plus `alt`, `control`, `shift`; handle clicks by a stable element name or tag rather than visual text.
- **2.1 custom inventory widgets:** `LuaGuiElement.inventory` + `slots_per_row`, `empty_slot_info`, `handle_cursor_transfer`, `handle_cursor_split`, `handle_open_item`, `handle_open_mod_item`, `handle_send_stack_to_trash`, `handle_send_stacks_to_trash`. Interaction raises `on_gui_inventory_action` (`element`, `slot`, `action` in `defines.inventory_actions`, `button`, `alt`/`control`/`shift`, `item?`, `quality?`).
- **`on_gui_opened` / `on_gui_closed` (changed in 2.1):** fields include `gui_type`, `element?`, `entity?`, `item?`, `equipment?`, `other_player?`, `surface_index?`, `inventory?`, `record?`. `on_gui_closed` is only raised while the player's controller is still valid (not on disconnect, death, or becoming a spectator); do not open another GUI inside it because the game force-closes newly opened GUIs. Close handlers should revalidate the player, GUI root, and nested/confirmation windows.
- User-facing GUI text uses LocalisedString values. Keep GUI state in `storage` only when it must survive ticks/frames and loading; derive presentation state locally when possible.

### Runtime Global Objects & Key 2.1 APIs
| Global | Class | Purpose |
| :--- | :--- | :--- |
| `game` | `LuaGameScript` | Main API: players, forces, surfaces, ticks, `create_force`, `create_surface`, `create_random_generator`, `play_music`, etc. |
| `script` | `LuaBootstrap` | Event registration/lifecycle, filters, custom event IDs, `active_mods`, `feature_flags`, `mod_name`, `level`. |
| `rendering` | `LuaRendering` | World-space shapes/text/sprites/animations (`draw_bitmap` new in 2.1). |
| `remote` | `LuaRemote` | Inter-mod interfaces: `add_interface`, `remove_interface`, `call`, `interfaces`. |
| `commands` | `LuaCommandProcessor` | Custom console commands: `add_command`, `remove_command` (do not persist save/load). |
| `rcon` | `LuaRCON` | `rcon.print(message)` to the calling RCON interface. |
| `prototypes` | `LuaPrototypes` | Read-only runtime prototype access; never `data.raw` at runtime. |
| `settings` | `LuaSettings` | `startup`, `global`, `player_default`, `get_player_settings(player)`. |
| `helpers` | `LuaHelpers` | Utility functions in all stages; many functions are runtime-only. |
| `storage` | table | Per-mod persisted table (see §1 Persistent State). |

- `defines` is the symbolic-constants table; Lua libraries (`log`, `serpent`, `require`, etc.) are global too (see §1 Lua Environment).
- **`helpers` (`LuaHelpers`):** Exists in all stages. Check `helpers.stage` (`"settings"` / `"prototype"` / `"runtime"`, new in 2.1), `helpers.instrument_mod`, `helpers.game_version`. Runtime-only helpers (not available in settings/prototype stages): `is_valid_sprite_path`, `is_valid_animation_path`, `is_valid_ambient_sound`, `is_valid_sound_path`, `parse_map_exchange_string`, `check_prototype_translations`, `create_profiler`, `recv_udp`. Other members: `table_to_json`, `json_to_table`, `write_file` (writes under `script-output`), `remove_path` (removes paths relative to `script-output`; **not** `remove_file`), `send_udp`, `encode_string`, `decode_string`, `direction_to_string`, `evaluate_expression`, `compare_versions`, `multilingual_to_lower`. UDP helpers (`send_udp` / `recv_udp`) require `--enable-lua-udp`.
- **`prototypes` (`LuaPrototypes`):** Read-only runtime prototype tables: `entity`, `item`, `fluid`, `recipe`, `technology`, `tile`, `equipment`, `equipment_grid`, `virtual_signal`, `damage`, `decorative`, `particle`, `autoplace_control`, `mod_setting`, `custom_input`, `custom_event`, `shortcut`, `recipe_category`, `module_category`, `fuel_category`, `ammo_category`, `quality`, `surface`, `surface_property`, `space_location`, `space_connection`, `item_group`, `item_subgroup`, `mod_data`, `utility_constants`, `font`, `map_gen_preset`, `style`. Filtered queries return `LuaCustomTable`s indexed by name: `get_entity_filtered`, `get_item_filtered`, `get_equipment_filtered`, `get_mod_setting_filtered`, `get_achievement_filtered`, `get_tile_filtered`, `get_decorative_filtered`, `get_fluid_filtered`, `get_recipe_filtered`, `get_technology_filtered`. `prototypes.get_history(type, name)` returns `{created = "<mod>", changed = {"<mod>", ...}}`.
- **`settings` (`LuaSettings`):** `startup`, `global`, `player_default`, and `get_player_settings(player)` are `LuaCustomTable`s of `ModSetting` tables. Read `.value`; overwrite your own runtime setting with `settings.global[name] = {value = ...}`, `settings.get_player_settings(player_index)[name] = {value = ...}`, `player.mod_settings[name] = {value = ...}`, or `settings.player_default[name] = {value = ...}`. Mods can only change their own settings; the console can change all. See §2 Mod Settings.
- **`script.feature_flags`:** Runtime dictionary mirroring prototype-stage `feature_flags` (`expansion` — new in 2.1, `quality`, `rail_bridges`, `space_travel`, `spoiling`, `freezing`, `segmented_units`, `expansion_shaders`).
- **Fluid API on `LuaEntity` (2.1 overhaul; `LuaFluidBox` and `entity.fluidbox` are gone):** `fluids_count` is the number of fluid storages; `FluidStorageIndex` ranges `1..fluids_count`. `Fluid = {name, amount, temperature?}` (`temperature` is always present when read; if omitted on write, the fluid's default temperature is used); `FluidAmount` is fixed-point with `1/2^24` precision.
  ```lua
  entity.get_fluid(index)                                  -- -> Fluid?
  entity.set_fluid(index, fluid)                           -- -> FluidAmount (fluid mandatory)
  entity.add_fluid(index, fluid)                           -- -> FluidAmount
  entity.remove_fluid(index, amount)                       -- -> Fluid?
  entity.clear_fluid(index)                                -- -> Fluid?
  entity.clear_fluids()                                    -- -> array[Fluid]
  entity.insert_fluid(fluid)                               -- -> FluidAmount
  entity.extract_fluid({name = "...", amount = n, minimum_temperature?, maximum_temperature?, temperature?}) -- -> FluidAmount
  entity.get_fluid_count(fluid?)                           -- -> FluidAmount
  entity.get_fluid_filter(index) / set_fluid_filter(index, filter?) -- -> LuaFluidPrototype? / boolean
  entity.get_fluid_capacity(index)                         -- -> FluidAmount
  ```
  Additional 2.1 members: `get_fluid_box_prototype(index)`, `get_fluid_box_neighbours(index)`, `fluidbox_neighbours`, `get_fluid_box_pipe_connections(index)`, linked-box connection helpers (`add/remove/get_fluid_box_linked_connection(s)`), `has_fluid_segment(index)`, `get_fluid_segment_id(index)`, `get/set/add/clear/remove_fluid_segment_fluid(index, ...)`, `get_fluid_segment_filter/capacity/extent_bounding_box(index)`. The prototype wrapper `LuaFluidBoxPrototype` still exists and adds `get_volume(quality?)`.
- **2.1 new runtime classes:** `LuaElectricNetwork`, `LuaElectricSubNetwork`, `LuaHeatPipeControlBehavior`, `LuaBoilerControlBehavior`, `LuaLabControlBehavior`, `LuaLandMineControlBehavior`, `LuaSingleFluidBoxControlBehavior`, `LuaItemGroup`, `LuaItemSubGroup`, `LuaNotificationQueue`, `LuaPin`, `LuaDebugAdapter`.
- **Other 2.1 runtime additions/changes (full checklist in §5.3):** entity mirroring (`LuaEntity.flip`, `mirroring`), `LuaSurface.global_electric_network` / `override_pollution_type` / `play_music`, `LuaPlayer` pins / `travel_to_space_platform` / `stack_transfers` / `cursor_transfer` / `cursor_split`, `LuaInventory.transfer_from_stack` / `transfer_from_inventory`, `LuaGuiElement` named tags + custom inventory widgets, `LuaRecipePrototype.categories` / `on_crafted_event`, `LuaQualityPrototype.roll_quality` / `get_roll_chances`, `Effect`/`EffectValue` (4-decimal precision, range -1000..1000), circuit wire color separation, and one-way 2.0 → 2.1 save/blueprint upgrades.

### Lua Environment, Libraries & `require()`
Factorio runs a sandboxed, modified **Lua 5.2.1** environment across all stages (official reference: [Libraries and functions](https://lua-api.factorio.com/latest/auxiliary/libraries.html)).
- **Deterministic / backported standard functions:**
  - `pairs()` / `next()`: iteration order follows insertion order (keys inserted first are iterated first). The first 1024 numbered keys are always iterated `1..1024` regardless of insertion order, so `pairs` is safe for array-like tables.
  - `math.random()`: deterministic; constant seed in the data stage; at runtime it uses the map's global RNG shared by core and all mods (calling it perturbs that sequence) and cannot be called outside event handlers or during loading; non-integer arguments are floored. `math.randomseed()` does nothing. Use `LuaRandomGenerator` (`game.create_random_generator()`) for isolated randomness.
  - All trigonometric, hyperbolic, exponential, and logarithmic math functions are custom deterministic implementations, equivalent for standard use.
  - `string.pack`, `string.packsize`, `string.unpack`: backported from Lua 5.4.6 for binary structure format strings.
  - `serpent`: global table pretty-printer (`serpent.block(tbl)`); cannot inspect LuaObjects; modified for determinism (comments off by default, no table addresses). Options `refcomment` and `tablecomment` (`true`/`false`/`maxlevel`) separately control self-reference and table-value comments.
- **Removed / restricted:**
  - `io`, `os`, `coroutine`, `loadfile()`, and `dofile()` are inaccessible. `package` and `debug` are Factorio-customized (no `package.loadlib`, external DLL/SO, or host paths).
  - `load()` cannot load binary chunks; its `mode` argument has no effect. `print()` writes to stdout, not the log file (only readable when Factorio is launched from the command line); use `log()` or `game.print()` for debugging.
  - `debug` exposes only `debug.getinfo()` and `debug.traceback()` by default; the rest of the debug library requires a command-line opt-in. `debug.getinfo()` adds flag `p`, filling `currentpc` with the current instruction index (or `-1` if the function is not on the call stack).
  - Do not rely on dynamic code loading (`load`/`loadstring`) or manual GC control (`collectgarbage`) in runtime scripts.
- **`require()` rules:**
  - Paths start at the mod root; `.` and `..` traversal are disabled, and files must end in `.lua`.
  - Core `lualib` is on the search path: `local util = require("util")` (provides `util.table.deepcopy` and `table.deepcopy`).
  - Cross-mod requires use double underscores: `require("__mod-name__.file")`.
  - **Cannot** be called in the console, in event handlers, or during `remote.call()`.
  - Require all files unconditionally (never gated on mod settings) to avoid multiplayer CRC mismatches; apply settings conditionally when adding/modifying `data.raw`.
- **Factorio-provided globals & debug helpers:**
  - `table_size(tbl)` → `uint32`: fast C++ count for tables with non-continuous keys (unlike `#tbl`); does **not** work on `LuaCustomTable` (use its `#` length operator instead).
  - `log(LocalisedString)`: writes to `factorio-current.log`; accepts LocalisedStrings and can print whole prototype tables in the data stage via `log(serpent.block(data.raw["item"]["sulfur"]))`.
  - `localised_print(LocalisedString)`: writes to stdout without polluting the log file (for external tooling).
  - `util.table.deepcopy` / `table.deepcopy`: provided by `require("util")`, not standard Lua 5.2.

### Inventories & Equipment
- LuaInventory accessors can return `nil` or an inventory that is later invalid. Always check `inventory.valid`.
- Item stack tables use `{name = "...", count = n, quality = "normal"}` in runtime API calls. Quality is significant when inserting or filtering item stacks.
- Equipment grids use `get_contents(quality?)` and `put({name = ..., count = 1, quality = ...})`-style stack forms depending on the API call. Check the exact method before adapting 1.1 code.
- Preserve quality when copying armor, modules, ammo, equipment, or item stacks; omitting `quality` normally means normal quality.
- 2.1 adds `LuaInventory.transfer_from_stack(source_stack)` and `LuaInventory.transfer_from_inventory(source_inventory, filter?)`, both returning the moved item count.
- `ItemFilter` tables use `{name?, quality?, comparator?}`. A **string** filter means `quality = "normal"` (comparator `"="`), matching normal quality only; a table with `quality` omitted matches any quality. Pass `quality` explicitly for quality-sensitive filters.
- Linked inventories and container contents can change on another tick or surface. Recheck source and destination inventories immediately before transfer.

---

## 2. Data Stage (`data.lua`, `data-updates.lua`, `data-final-fixes.lua`)

### Critical Rules
- **Prototype-stage global objects** (see Prototype Docs):
  - `data` (`Data`): all prototypes; read `data.raw[prototype_type][internal_name]` and create with `data:extend({...})`. `data.is_demo` is engine-set and must not be used by mods. Prototypes are validated at the end of the stage; extra properties are ignored and missing required properties error or fall back to defaults.
  - `mods` (`Mods`): dictionary active mod name → version string (`if mods["pizza"] then ...`; compare versions with `helpers.compare_versions(mods["base"], "2.1.0")`).
  - `settings` (`Settings`): startup mod setting values only (`settings.startup[name].value`); settings prototypes can no longer be modified once the settings stage ends.
  - `feature_flags` (`FeatureFlags`): booleans `expansion` (new in 2.1), `quality`, `rail_bridges`, `space_travel`, `spoiling`, `freezing`, `segmented_units`, `expansion_shaders`; gate prototypes with `if feature_flags["spoiling"] then ... end`.
  - `helpers` (`LuaHelpers`): utility functions; exists in all stages, but many helpers are runtime-only (see `helpers.stage`).
  - `defines`: symbolic constants table; Lua libraries (`Libraries and functions`) are also available.
- **Prototypes vs. Types & inheritance:** `Prototypes` are game templates with a concrete `type` string registered in `data.raw`; abstract prototypes cannot be created directly and serve as base classes. Properties are inherited through a multi-level prototype tree, e.g. `PrototypeBase → Prototype → EntityPrototype → EntityWithHealthPrototype → EntityWithOwnerPrototype → ContainerPrototype ('container')`. `PrototypeBase` provides common fields: `type`, `name`, optional `order`, `localised_name`, `localised_description`, `factoriopedia_description`, `subgroup`, `hidden`, `hidden_in_factoriopedia`, `factoriopedia_simulation`; `Prototype` adds `factoriopedia_alternative`, `custom_tooltip_fields`. `Types` are reusable nested data structures (e.g., `Position`, `Color`, `AutoplaceSpecification`). See `auxiliary/prototype-tree.html`.
- **NEVER guess internal prototype names** (especially Space Age `autoplace-control`, `resource`, `tile`, `planet`, or `recipe` IDs). Check existence first:
  ```lua
  local proto = data.raw["autoplace-control"]["tungsten-ore"]
  if proto then
    -- safe to mutate
  end
  ```
- When modifying groups of prototypes, iterate over `data.raw[type]` rather than hardcoding lists.
- **Stage isolation & ordering:** Settings and prototype stages each create a shared Lua state for their three rounds and discard it at the end—Lua variables/functions do not carry across stages. Mod order is dependency-chain depth (shorter chains first), then natural sort of internal mod names. Within each stage, **all** mods run `stage.lua`, then **all** mods run `stage-updates.lua`, then **all** mods run `stage-final-fixes.lua`. Prototype changes are tracked (`prototypes.get_history(type, name)` at runtime returns `{created = "<mod>", changed = {"<mod>", ...}}`). Prototype files cannot access `game`, `storage`, `script`, or runtime Lua classes; `data` is unavailable at runtime (use `prototypes`).
- Use `mods["mod-name"]` in settings/data stages to detect enabled mods; the runtime check is `script.active_mods["mod-name"]` (mod name → version). The settings stage also has `mods` and `helpers`, but no user setting values, data-stage prototypes, or remote interfaces.
- Settings are loaded before prototypes. In prototype stage use `settings.startup["setting-name"].value`; in control stage use `settings.global["setting-name"].value`, `settings.get_player_settings(player)["setting-name"].value` (or `player.mod_settings["setting-name"].value`), `settings.player_default["setting-name"].value`, or `settings.startup["setting-name"].value` as applicable.

### Mod Settings (`settings.lua`, `settings-updates.lua`, `settings-final-fixes.lua`)
- **Stage & creation:** Settings are prototypes defined with `data:extend({...})` during the settings stage (loads before the prototype stage). Order: all mods' `settings.lua` → all mods' `settings-updates.lua` → all mods' `settings-final-fixes.lua` (mod order: dependency-chain depth, then natural name sort). The stage's shared Lua state is discarded at the end; no user setting values, data-stage prototype data, or remote interfaces are available while defining settings, so you cannot create settings based on setting values. `mods["other-mod"]` works in this stage. At the end, settings prototypes are built and the player's `mod-settings.dat` (in the mods folder) is read; startup values then appear in the prototype stage as `settings.startup`.
- **Common prototype fields:** mandatory `type` (one of the five setting types), `name` (globally unique; prefix with the mod name), `setting_type`; optional `order`, `localised_name`, `localised_description`, `hidden`. Setting prototypes remain in `data.raw["<setting-type>"][name]` until the end of the settings stage.
- **Scopes (`setting_type`):**
  - `"startup"`: available in prototype stage via `settings.startup[name].value` (also readable in control stage); requires restart to change and **must match** between client and server in multiplayer.
  - `"runtime-global"`: control stage via `settings.global[name].value`; stored per save, editable live (admins only on servers).
  - `"runtime-per-user"`: control stage via `settings.get_player_settings(player)[name].value` or `player.mod_settings[name].value`; per-player instance. On joining a server, the player's local "keep mod settings per save" option decides whether local values sync to the loaded save or the save's values are used. (`per_user` is **not** a valid property.)
- **Setting types and type-specific properties:**

  | `type` | `default_value` | Optional fields |
  | :--- | :--- | :--- |
  | `bool-setting` | boolean | `forced_value` (boolean; only loaded when `hidden = true`) |
  | `int-setting` | int64 | `minimum_value`, `maximum_value`, `allowed_values` (array of int64; renders as dropdown; a single value forces it) |
  | `double-setting` | double | `minimum_value`, `maximum_value`, `allowed_values` (array of double; renders as dropdown; a single value forces it) |
  | `string-setting` | string | `allow_blank` (default `false`), `auto_trim` (default `false`), `allowed_values` (array of strings; dropdown; a single value forces it; items are localizable with tooltips) |
  | `color-setting` | Color `{r, g, b, a}` | `forced_value` (Color; only loaded when `hidden = true`) |

- **Order & hidden:** Settings are sorted by mod, then by the `order` string, then by setting name. `hidden = true` hides a setting from GUIs so players cannot see or change it, but mods can still access it; combine `hidden` with `forced_value` (bool/color) or a single-entry `allowed_values` array (int/double/string) to lock it.
- **Changing another mod's settings (data stage):** In `settings-updates.lua` / `settings-final-fixes.lua`, mutate `data.raw["<setting-type>"][name]` (e.g., set `.order = "abc"`, or force a value with `.hidden = true`, `.allowed_values = {"no"}`, `.default_value = "no"`). Hidden settings remain accessible to mods.
- **Reading settings (always `.value`):** prototype stage `settings.startup[name].value`; control stage `settings.global[name].value`, `settings.get_player_settings(player)[name].value` / `player.mod_settings[name].value`, `settings.startup[name].value`, and `settings.player_default[name].value` (default per-player settings for future joiners; changing it only affects players joining later). For `allowed_values` string settings, `.value` is the original string value, not its localization.
- **Writing settings:** Mods can only change their own runtime settings by overwriting the `ModSetting` table: `settings.global[name] = {value = ...}`, `settings.get_player_settings(player_index)[name] = {value = ...}` (or `player.mod_settings[name] = {value = ...}`), `settings.player_default[name] = {value = ...}`. The in-game console can change all player settings.
- **Caching & change events:** Accessing `settings.global` / `get_player_settings` repeatedly is expensive (comparable to `game.*prototypes[...]`). Cache the settings table/value inside the event that uses it. If caching outside events, refresh runtime-global locals in `defines.events.on_runtime_mod_setting_changed`, which provides `tick`, `name`, `player_index?` (set when a global setting is changed via the GUI or when a player's runtime-per-user setting changes), `setting_type` (`"runtime-global"` or `"runtime-per-user"`), and `setting`. It fires only on live changes—never on load and never for startup settings.
- **Localization (`locale/en/locale.cfg`):** `[mod-setting-name]`, `[mod-setting-description]`, `[string-mod-setting]` (`<setting-name>-<dropdown-item-name>=...`; falls back to raw dropdown item name if missing), and `[string-mod-setting-description]` (`<setting-name>-<dropdown-item-name>=...` for dropdown tooltips).
- **Multiplayer CRC tip:** never conditionally `require(...)` based on mod settings; require everything and conditionally add/modify `data.raw` using settings, otherwise CRC checks fail and multiplayer errors occur.
- Use stable setting keys, define migration/fallback behavior if renamed/removed, and never store setting prototypes or `LuaCustomTable` settings tables inside `storage`.

### Data Module Helpers
- Use `table.deepcopy` (from `local util = require("util")`, also `util.table.deepcopy`) for copying prototype tables. Mutate nested tables carefully because modifying a copied prototype may otherwise affect shared fallback data.
- Keep new prototypes in `data:extend({ ... })`; adding directly to `data.raw` may be valid for data updates, but `data:extend` is the normal creation path.
- Reserve exact prototype IDs and names in `info.json` dependencies. Prefix mod-owned names with the mod name to avoid collisions.
- Use existing vanilla or dependency-owned prototypes as templates rather than duplicating large nested sound, icon, or entity tables.
- Gate optional Space Age features with `feature_flags` in the data stage and compare mod versions with `helpers.compare_versions`; inspect which mods created/changed a prototype at runtime with `prototypes.get_history(type, name)`.
- For 2.0 → 2.1 prototype additions/changes, see §5.2; `types.html` documents reusable nested `Types`, and `auxiliary/prototype-tree.html` shows the full inheritance tree.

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
  - **Recipe categories:** Recipes use `categories` (array of `RecipeCategoryID`, default `{"crafting"}`, must be non-empty). Several compound/catch-all categories were reworked or removed (e.g., `basic-crafting`, `chemistry-or-cryogenics`, `pressing`); recipes can declare multiple independent categories. The base `"crafting"` category cannot contain fluid ingredients or products.
  - **RecipePrototype new 2.1 fields:** `requires_ingredients_to_unlock_results` (defaults to the recipe's `hidden` value), `recycle_to_ingredients_of` (read by the recycler mod's `recycling.lua`, discarded after load), `sort_item_ingredients` (default `true`), `can_set_quality`, `raise_on_crafted` (default `false`; raises `RecipeCraftedEvent` via `LuaRecipePrototype.on_crafted_event`, currently only for crafting machines).
  - **New prototype types:** `electric-energy-interface-equipment` (`ElectricEnergyInterfaceEquipmentPrototype`) and `rotated-animation` (`RotatedAnimationPrototype`, usable with `LuaRendering.draw_animation`).
  - **Crafting machines:** `CraftingMachinePrototype` now defines `module_slots`, `quality_affects_module_slots`, `allowed_effects`, `allowed_module_categories`, `effect_receiver`.
  - **Renamed prototypes:** Some Space Age recipes/prototypes were renamed (e.g., `"molten-iron"` → `"iron-ore-melting"`). Always check `data.raw` instead of assuming 2.0 names.
  - **Quality scaling:** Quality effect values in prototypes were divided by 10 in 2.1 so prototype and runtime values match GUI percentages; runtime effects use `Effect`/`EffectValue` (`EffectValue` keeps 4 decimal places, range `-1000.0000..1000.0000`, e.g. `0.5678` = 56.78%).
  - See §5.2 for the complete 2.1 prototype delta checklist (fluid temperature fields, mirroring, selection-tool pre-selection events, music filters, quality/spoil fields, entity/circuit changes, etc.).

### Migrations
- Put Lua migrations under `migrations/*.lua`; put JSON prototype rename/type migrations under `migrations/*.json`. Name files with a predictable version prefix, e.g. `1.2.0.lua` (lexicographic order).
- **Execution order:** mod load order first, then migration filename lexicographically; **all JSON migrations run before any Lua migration**. Saves remember applied migration filenames per mod and never run a migration twice. Adding a mod to an existing save runs all of that mod's migrations. Clients joining a running multiplayer server do not rerun migrations (the server already migrated the save).
- **Relative to lifecycle (see §5.1):** a newly added mod runs `on_init()` then migrations (and not `on_load`); an existing mod runs migrations then `on_load()`; `on_configuration_changed()` follows for all mods if configuration changed.
- **JSON migrations** change a prototype into another (rename or type change). Renaming an entity keeps its `unit_number` and keeps entity references in `storage` valid; changing an entity's **type** gives it a new `unit_number` and invalidates stored entity references. Prototype references in `storage` stay valid through rename/type changes, but become invalid if the prototype is removed. Ghosts that cannot be migrated (e.g., type change/unbuildable) may be removed instead.
- **Lua migrations** run in the mod's Lua state with full `game` access (a temporary Lua state is created if the mod has no `control.lua`) and can change game state before runtime handlers run. The game automatically resets recipes and technologies whenever mods, prototypes, or startup settings change—no need to reset them in migrations.
- Do not assume `on_configuration_changed` replaces migration files. Migrations handle save-version changes; `on_configuration_changed` initializes and repairs live state after a load.
- Guard migration code for missing mods, surfaces, forces, entities, and removed prototypes; use `event.migrations` in `on_configuration_changed` to see old → new prototype names (`""` = removed).

---

## 3. Space Age (`space-age`) Specific Gotchas

- Always declare `"space-age"` in `info.json` `dependencies` if you reference planets, quality, elevated rails, or Space Age prototypes directly (or use `"? space-age"` for optional compatibility and guard with `if mods["space-age"] then` in data stage / `script.active_mods["space-age"]` in control stage).
- **Quality:** Recipes, items, and entities can have a `quality` (`LuaQualityPrototype` / string name like `"normal"`, `"uncommon"`, `"rare"`, `"epic"`, `"legendary"`). Pass `quality` when matching or inserting stacks if quality matters.
- Quality stack APIs commonly accept `quality = "quality-name"`; pass it explicitly for quality-sensitive inserts and checks.
- Prototype lookup with quality must use the quality-specific API/prototype context. Do not infer entity or item quality from a normal prototype name alone.
- 2.1 quality APIs: `LuaQualityPrototype.roll_quality(quality_effect, quality_seed, force?)` and `get_roll_chances(quality_effect, force?)`; quality effects use `EffectValue` (4-decimal fixed precision, range `-1000.0000..1000.0000`; `0.5678` = 56.78%). `QualityPrototype` gained module/spoil/rolling-stock/science-capacity multipliers and chain-probability fields. `ItemFilter` string filters match **normal quality only**; a table with `quality` omitted matches any quality.
- **Surfaces vs. Planets:**
  - Each planet (Nauvis, Vulcanus, Gleba, Fulgora, Aquilo) is a `surface` tied to a `LuaPlanet`: `surface.planet :: LuaPlanet?` (use `LuaPlanet.associate_surface` to create a new planet–surface association).
  - Space platforms are also surfaces: `surface.platform :: LuaSpacePlatform?`.
  - 2.1 runtime surface fields: `surface.global_electric_network :: LuaElectricSubNetwork?`, `surface.override_pollution_type :: Pollutant?`, and `surface.play_music(spec)`.
  - Always check `surface.planet` or `surface.platform` before assuming a surface is Nauvis or a walkable planet.
  - Use `game.surfaces[surface_name]` or `game.get_surface(surface_name)`-style lookup depending on the API operation, and verify `surface.valid` before storing or using it.
  - Planet and platform surfaces may have different entity, logistic, and character rules. Do not assume every surface has a character or a planet-owned map.
- **Player Surface Switching:** When a player moves between surfaces (e.g., Remote View vs. physical character travel), `player.physical_surface` (`LuaSurface`) may differ from `player.surface`. Use `player.physical_surface` when checking where the player's body is; `physical_surface_index` and `physical_controller_type` give the physical controller's surface/controller (in remote view, `physical_controller_type` is the controller the player returns to).
- `player.surface` is the surface currently being viewed or controlled, while `player.physical_surface` is the surface containing the player's physical character.
- On surface change events, revalidate the new surface and the player's character because the character may be `nil` during the transition.
- Linked containers and rails belong to surfaces; never store a container reference alone as if it were a cross-surface entity that remains valid forever.

---

## 4. Logging, Debugging & Quick Verification
- **Logging/printing:** `log(LocalisedString)` writes to `factorio-current.log` (available in data and runtime stages; accepts LocalisedStrings; use `log(serpent.block(tbl))` or `log(serpent.block(data.raw["item"]["sulfur"]))` to inspect tables/prototypes). `localised_print()` and Lua `print()` write to stdout only (not the log); `game.print()` / `player.print()` write in-game chat. Use `game.print`/`player.print` for player-visible messages, not debugging.
- **Runtime validation helpers:** `helpers.check_prototype_translations()` logs missing/invalid locale entries (and prints true/false when called from the console); `helpers.is_valid_sprite_path`, `is_valid_animation_path`, `is_valid_ambient_sound`, and `is_valid_sound_path` validate asset references; `helpers.create_profiler()` returns a `LuaProfiler` (cannot be serialized). These are runtime-only. `helpers.stage` reports the active stage (`"settings"` / `"prototype"` / `"runtime"`), and `helpers.game_version` returns the engine version.
- **Debugging / tooling:** `debug.getinfo()` (supports flag `p` → `currentpc`) and `debug.traceback()` are available by default; other `debug` functions require a command-line opt-in. Launch with `--dap` to expose `LuaDebugAdapter` (DAP over stdin/stdout in single-session mode). `--instrument-mod <mod-name>` enables Instrument Mode for one mod (loads `instrument-settings.lua`, `instrument-data.lua`, `instrument-after-data.lua`, and `instrument-control.lua` around the normal stages; disables multiplayer; `helpers.instrument_mod` names the mod; adds `LuaGuiElement.actual_size`).
- **Automated tests (new in 2.1):** when started with `--test-scenario` or `--test-save`, call `script.finish_test(passed?)` to exit after the current tick (exit code 0 on pass, 1 on fail); read `script.test_arg` for `--test-arg`. `script.test_arg` and `script.finish_test` are new in 2.1.
- **Machine-readable docs & source version:** `https://lua-api.factorio.com/latest/prototype-api.json` and `https://lua-api.factorio.com/latest/runtime-api.json` (format `api_version` 6) provide code-completion/tooling data. Official docs `latest` currently maps to Factorio **2.1.28**; entries marked `new`/`changed` are changes after 2.0.77 (see §5).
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

---

## 5. Official 2.1 Docs Reference & API Delta Checklist

Sources (checked against `latest` = **Factorio 2.1.28**):
- [Libraries and functions](https://lua-api.factorio.com/latest/auxiliary/libraries.html)
- [Tutorial:Mod settings (Factorio Wiki)](https://wiki.factorio.com/Tutorial:Mod_settings)
- [Prototype Docs](https://lua-api.factorio.com/latest/index-prototype.html) · [Prototypes](https://lua-api.factorio.com/latest/prototypes.html) · [Types](https://lua-api.factorio.com/latest/types.html) · [Prototype inheritance tree](https://lua-api.factorio.com/latest/auxiliary/prototype-tree.html)
- [Runtime Docs](https://lua-api.factorio.com/latest/index-runtime.html) · [Events](https://lua-api.factorio.com/latest/events.html) · [Classes](https://lua-api.factorio.com/latest/classes.html) · [Concepts](https://lua-api.factorio.com/latest/concepts.html) · [Defines](https://lua-api.factorio.com/latest/defines.html)
- Auxiliary: [Data lifecycle](https://lua-api.factorio.com/latest/auxiliary/data-lifecycle.html) · [Storage](https://lua-api.factorio.com/latest/auxiliary/storage.html) · [Migrations](https://lua-api.factorio.com/latest/auxiliary/migrations.html) · [Mod structure](https://lua-api.factorio.com/latest/auxiliary/mod-structure.html) · [JSON docs: prototype](https://lua-api.factorio.com/latest/auxiliary/json-docs-prototype.html) · [JSON docs: runtime](https://lua-api.factorio.com/latest/auxiliary/json-docs-runtime.html) · [Instrument Mode](https://lua-api.factorio.com/latest/auxiliary/instrument.html)

### 5.1 Data Lifecycle & Save Startup Order
1. **Mod order:** dependency-chain depth first (shorter chains first), then natural sort of internal mod names. This order applies to stage rounds and runtime event delivery; `script.get_event_order()` returns it.
2. **Settings stage (game startup):** one shared Lua state for the stage. All mods run `settings.lua` in mod order, then all mods run `settings-updates.lua`, then all mods run `settings-final-fixes.lua`. Settings are defined with `data:extend`; no user setting values, data-stage prototypes, or remote interfaces exist yet. At the end, settings prototypes are built, `mod-settings.dat` is read, and the Lua state is discarded.
3. **Prototype stage (game startup):** one shared Lua state for the stage. All mods run `data.lua`, then all mods run `data-updates.lua`, then all mods run `data-final-fixes.lua`. `settings.startup` is populated; settings prototypes can no longer be modified. Prototypes are validated at the end, changes are recorded in prototype history, and the Lua state is discarded.
4. **`control.lua` (save startup):** runs in a fresh per-mod Lua state on every save load (no game restart needed for `control.lua` edits). Register events (`script`), remote interfaces (`remote`), and custom commands (`commands`). `game` and `rendering` are unavailable; `storage` is not yet restored—do not initialize it here. Event subscriptions and custom commands do not persist through save/load.
5. **`on_init()`:** only for a new save or a mod new to the save (adding `control.lua` to an existing mod counts as new). Full `game` and `storage` access; scenario scripts are treated like mods. Runs before migrations for a new mod; `on_load` is not run for a new mod. No events are raised for the mod until it finishes.
6. **Migrations:** JSON migrations first, then Lua migrations; they run in the mod's Lua state with `game` available. Applied migrations are remembered per save by filename and never rerun; adding a mod to an existing save runs all its migrations. Existing mods run migrations before `on_load`. Clients joining a running multiplayer session do not rerun migrations.
7. **`on_load()`:** runs for mods already part of the save, including clients joining a running multiplayer session. `game` is unavailable; `storage` is restored just before `on_load` and is read-only (writing errors). Only legitimate uses: re-setup unregistered metatables, re-setup conditional event handlers, create local references to `storage`. No events are raised for the mod until it finishes. On multiplayer join, only `control.lua` + `on_load` run—event registrations must match the host.
8. **`on_configuration_changed()`:** runs for all mods when configuration changed (game/mod version changed, mod added/removed, startup setting changed, prototype added/removed, migration applied). Full `game` and `storage` access. Not called for a joining multiplayer client. Event fields: `old_version?`, `new_version?`, `mod_changes`, `mod_startup_settings_changed`, `migration_applied`, `migrations`.
9. When these steps finish, the save is running and all API objects are available in event handlers.

### 5.2 Prototype Docs — 2.1 Delta Checklist (after 2.0.77)
Docs pages mark 2.1 changes with `new` / `changed` (tooltip "after 2.0.77"). Re-check the individual prototype page before mutating a 2.0 prototype. Key deltas:
- **New prototype types:** `electric-energy-interface-equipment` (`ElectricEnergyInterfaceEquipmentPrototype`); `rotated-animation` (`RotatedAnimationPrototype`, usable with `LuaRendering.draw_animation`).
- **`RecipePrototype`:** `categories` (array, default `{"crafting"}`, non-empty; `"crafting"` cannot hold fluid ingredients/products), `requires_ingredients_to_unlock_results` (defaults to the recipe's `hidden` value), `recycle_to_ingredients_of` (recycler mod reads it, engine discards after load), `sort_item_ingredients` (default `true`), `can_set_quality`, `raise_on_crafted` (default `false`; crafting machines raise `RecipeCraftedEvent`, whose ID is `LuaRecipePrototype.on_crafted_event`).
- **`CraftingMachinePrototype`:** `module_slots`, `quality_affects_module_slots`, `allowed_effects`, `allowed_module_categories`, `effect_receiver`.
- **`MiningDrillPrototype` & mirroring:** `use_mirroring`, `migrate_horizontal_mirroring`; runtime `LuaEntity.mirroring` (RW bool) and `LuaEntity.flip{horizontal=..., by_player?}`; `on_player_flipped_entity` / `on_blueprint_settings_pasted`.
- **`SelectionToolPrototype`:** `send_pre_selection_events = true` enables best-effort `on_player_start_selected_area`, `on_player_change_selected_area`, and `on_player_cancel_selected_area` (may be dropped/reordered after load or in multiplayer).
- **`AmbientSound`:** `title`, `planets`, `surface_names`, `play_on_all_surfaces`, `exclude_planets`, `exclude_surface_names`; paired with `game`/`player`/`force`/`surface.play_music`, `LuaPlayer.current_music`, and `on_player_music_changed`.
- **Fluids / temperature:** `FluidPrototype.spent_fluid` (`SpentFluidSpecification`) and `draw_as_glow`; boilers, generators, fusion reactors, and fusion generators add `minimum_input_temperature` / `maximum_input_temperature`; `Fluid` concept gains optional `temperature`; `LuaFluidBoxPrototype.get_volume(quality?)`; runtime fluid API moved from `LuaFluidBox` to `LuaEntity`.
- **Items / quality / spoiling:** `ItemPrototype` gains `fuel_categories` (at least one required when `fuel_value` is nonzero), `spoil_quality_min`, `spoil_quality_max`, `spoil_quality_change`, `quality_affects_spoil_ticks`, `lab_ignores_spoil_percent`, `science_capacity`, `space_platform_request_priority`; `QualityPrototype` gains `module_quality_multiplier`, `spoil_ticks_multiplier`, module multipliers (`module_consumption/speed/productivity/pollution/quality_multiplier`), `mining_drill_module_slots_bonus`, `cargo_wagon_inventory_size_multiplier`, `locomotive_power_multiplier`, `rolling_stock_max_speed_multiplier`, `science_capacity_multiplier`, `chain_probability`, `previous_probability`, `previous_chain_probability`; `Effect`/`EffectValue` concepts added.
- **Entity / circuit / blueprint fields:** `circuit_wire_max_distance`, `draw_copper_wires`, `draw_circuit_wires`, and direction-indexed `circuit_connector` definitions; `has_direction`, `two_direction_only`, `tall`, container `direction_count`; `spawn_blocked_trigger`, `ghost_build_sound`; blueprint `build_preview_tints`, `draw_collision_indicators`; `CargoBayPrototype.allow_unloading` / `use_unloading_distance_limit`.
- **Feature flags / defines:** `feature_flags.expansion` is new in 2.1; new `defines.constant` (`default_icon_size`), `defines.electric_interface_mode`, `defines.inventory_actions`; `UtilityConstants` changed.
- **Many prototypes marked `changed`** — e.g., `AmbientSound`, `AssemblingMachinePrototype`, `BoilerPrototype`, `CarPrototype`, `ContainerPrototype`, `CraftingMachinePrototype`, `EntityPrototype`/`EntityWithHealthPrototype`, `FluidPrototype`, `FluidTurretPrototype`, `FluidWagonPrototype`, `FusionGeneratorPrototype`, `FusionReactorPrototype`, `GeneratorPrototype`, `HeatPipePrototype`, `InfinityContainerPrototype`, `InserterPrototype`, `ItemPrototype`, `LabPrototype`, `LinkedContainerPrototype`, `LoaderPrototype`, `LocomotivePrototype`, `LogisticContainerPrototype`, `MiningDrillPrototype`, `ModulePrototype`, `PipePrototype`, `PipeToGroundPrototype`, `ProxyContainerPrototype`, `PumpPrototype`, `QualityPrototype`, `RocketSiloPrototype`, `RollingStockPrototype`, `SelectionToolPrototype`, `ShortcutPrototype`, `SpaceConnectionPrototype`, `SpaceLocationPrototype`, `SpiderVehiclePrototype`, `SplitterPrototype`, `StorageTankPrototype`, `TilePrototype`, `TurretPrototype`, `UtilityConstants`/`UtilitySounds`/`UtilitySprites`, `VehiclePrototype`. Check the relevant page before writing 2.0 field layouts.

### 5.3 Runtime Docs — 2.1 Delta Checklist (after 2.0.77)
- **New events:** `RecipeCraftedEvent` (`RecipePrototype.raise_on_crafted`), `on_blueprint_settings_pasted`, `on_gui_inventory_action`, `on_next_day_started`, `on_player_cancel_selected_area`, `on_player_change_selected_area`, `on_player_color_changed`, `on_player_music_changed`, `on_player_start_selected_area`, `on_player_super_forced_selected_area`.
- **Changed events:** `on_gui_closed`, `on_gui_opened`, `on_player_alt_reverse_selected_area`, `on_player_alt_selected_area`, `on_player_deconstructed_area`, `on_player_respawned`, `on_player_reverse_selected_area`, `on_player_rotated_entity`, `on_player_selected_area`, `on_player_setup_blueprint`.
- **New classes:** `LuaBoilerControlBehavior`, `LuaDebugAdapter`, `LuaElectricNetwork`, `LuaElectricSubNetwork`, `LuaHeatPipeControlBehavior`, `LuaItemGroup`, `LuaItemSubGroup`, `LuaLabControlBehavior`, `LuaLandMineControlBehavior`, `LuaNotificationQueue`, `LuaPin`, `LuaSingleFluidBoxControlBehavior`.
- **New/changed `LuaBootstrap` (`script`) members:** `get_event_name(event)` (new), `new_notification_queue()` (new), `finish_test(passed?)` (new), `test_arg` (new, read `--test-arg`), `feature_flags` changed (`expansion` added). Existing useful members: `on_event`, `on_init`, `on_load`, `on_configuration_changed`, `on_nth_tick`, `set_event_filter`/`get_event_filter`, `register_on_object_destroyed`, `register_metatable`, `generate_event_name`, `get_event_id`, `get_event_handler`, `get_event_order`, `raise_event`, `active_mods`, `mod_name`, `level`.
- **New `LuaHelpers` (`helpers`) members:** `stage`, `instrument_mod`, `is_valid_ambient_sound`, `is_valid_animation_path`; use `remove_path` (there is no `remove_file`).
- **`LuaEntity`:** 2.1 fluid API overhaul (above); `flip`, `get_signals_changed`, `protected`, runtime tooltip fields (`set/get/clear_tooltip_field(s)`), `neighbour_connectable_connections`, `underground_belt_neighbour`, `wall_neighbours`, `cliff_neighbours`, `pump_input_rail_targets`/`pump_output_rail_targets`, stored durability helpers; `apply_upgrade` and `get_item_insert_specification` signatures changed.
- **`LuaPlayer`:** `LuaPin` support (`get_pins`, `clear_pins`, changed `add_pin`), `travel_to_space_platform`, `stack_transfers`, `cursor_transfer`, `cursor_split`, `saved_logistic_filters`, `quick_bar_width`, `disable_space_map`, `toggle_menu_leaves_remote_view`, `hide_locked_prototypes_in_factoriopedia`, `respawn_quality`, `current_music`, `mining_progress`, `editor_settings`, `close_technology_gui`, `open_prototype_explorer_gui`; `opened` type changed.
- **`LuaSurface`:** `global_electric_network`, `override_pollution_type`, `play_music`; `global_effect` now `Effect`.
- **`LuaGuiElement`:** named tag helpers (`get_tag`, `set_tag`, `remove_tag`, `get_tag_names`), custom inventory widget fields/events, `secondary_number`, `opacity`, `zoom_limits`; `mouse_button_filter` type changed.
- **`LuaForce`:** `is_visible`, `set_script_visible`, `get_script_visible`, `get_space_platforms`, alert helpers (`add_alert`, `add_custom_alert`, `remove_alert`), `unlock_logistic_network`, `unlock_travel_to_space_platforms`, `cargo_landing_pad_limit`, `max_cargo_bay_unloading_distance`, `play_music`.
- **`LuaInventory` / `LuaPrototypes` / recipes / quality:** `LuaInventory.transfer_from_stack`/`transfer_from_inventory`; `LuaPrototypes` now exposes `item_group`/`item_subgroup` (new `LuaItemGroup`/`LuaItemSubGroup` classes) and changed `utility_constants`; `get_history(type, name)`; `LuaRecipePrototype` adds `categories`, `can_set_quality`, `on_crafted_event`, `get_ingredient_quality`, `get_product_quality`, `get_product_amount`; `LuaQualityPrototype` adds `roll_quality`, `get_roll_chances`, new multipliers.
- **Other classes:** `LuaGameScript.delete_blueprint_library`, `play_music`, `player_death_notifications_enabled`/`space_platform_death_notifications_enabled`; `LuaRendering.draw_bitmap` (new; all `draw_*` signatures changed); `LuaTransportLine.get_item_position`/`index`; `LuaUndoRedoStack.undo()`/`redo()` (new); `LuaLogisticSections.get_section`/`remove_section` changed; `LuaFluidBoxPrototype.get_volume(quality?)`.
- **Defines (2.1):** new `defines.constant`, `defines.electric_interface_mode`, `defines.inventory_actions`; changed `alert_type`, `control_behavior`, `entity_status`, `events`, `gui_type`, `input_action`, `inventory`, `prototypes`, `relative_gui_type`, `selection_mode`, `target_type`. `defines.direction` has 16 values (`north`..`northnorthwest`, 0–15).
- **Key new/changed concepts (2.1):** `Effect` / `EffectValue` (4-decimal fixed precision, range `-1000..1000`), `FluidStorageIndex` (1..`fluids_count`), `Fluid` (adds `temperature`), `ItemFilter` (quality-aware), `GameViewSettings` changed, `GuiElementType`/`ElemType`/`MouseButtonFlags` changed, `EmptySlotInfo`/`ActiveMouseButtonFlags`, `SavedLogisticFilters`/`SavedLogisticSection`/`LogisticSectionIndex`, `RuntimeTooltipField`, `PlayMusicSpecification`, `AlertFilter`, `TileCollisionMask`, `Debug*` DAP types.
- **Tooling:** `--dap` → `LuaDebugAdapter`; `--instrument-mod` → Instrument Mode; `--test-scenario` / `--test-save` + `--test-arg` → `script.finish_test` / `script.test_arg`; machine-readable `prototype-api.json` / `runtime-api.json`.