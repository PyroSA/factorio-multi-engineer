# Factorio 2.0 / 2.1 (Space Age) Modding Rules — AI Context

**STOP:** Do NOT write Factorio 1.1 Lua. Follow these 2.0/2.1 rules strictly. If you are unsure of an exact prototype name, property, or API method, iterate/check `data.raw` or ask instead of guessing.

---

## 1. Runtime Stage (`control.lua`) Breaking Changes

| 1.1 (REMOVED / BROKEN) | 2.0 / 2.1 (USE THIS) | Notes |
| :--- | :--- | :--- |
| `global.foo` | `storage.foo` | `global` was completely renamed to `storage`. |
| `game.entity_prototypes` | `prototypes.entity` | Also `prototypes.item`, `prototypes.recipe`, `prototypes.fluid`, `prototypes.technology`, `prototypes.tile`, `prototypes.surface`, etc. |
| `game.table_to_json()` | `helpers.table_to_json()` | Also `helpers.json_to_table()`, `helpers.encode_string()`, `helpers.write_file()`, `helpers.direction_to_string()`. |
| `game.is_valid_sprite_path()` | `helpers.is_valid_sprite_path()` | Moved off `game` onto `helpers`. |
| `player.game_view_settings` | Still valid, check docs | Check `LuaPlayer.character` validity before accessing character-only props. |
| `entity.get_inventory(defines.inventory.chest)` | Still valid | Always verify `if inv and inv.valid then`. |
| `defines.direction.north` (`0`) | `defines.direction.north` (`0`) | Directions are now **16-way** (0–15) instead of 8-way (0–7). Do NOT hardcode integer offsets like `dir + 2` for 90°; use `dir + 4` or `defines.direction`. |
| `surface.set_tiles()` with `correct_tiles` | `surface.set_tiles(tiles, true)` | Keep tile corrections enabled unless explicitly unwanted. |
| `force.recipes[name].enabled` | Still valid | To read *prototype* defaults, use `prototypes.recipe[name]`. |
| `event.entity` in `on_player_mined_entity` | `event.entity` | Always guard `if not (entity and entity.valid) then return end` at top of handlers. |

### Persistent State & Multiplayer Safety
- Initialize all state in **both** `script.on_init` and `script.on_configuration_changed`.
- Never cache `LuaEntity`, `LuaSurface`, or `LuaPlayer` objects across ticks without checking `.valid` before use.
- Never store functions, metatables, or `defines.*` references inside `storage`.
- Never use `math.random` in `control.lua` for gameplay state (causes desyncs); use `LuaRandomGenerator` via `game.create_random_generator()`.

---

## 2. Data Stage (`data.lua`, `data-updates.lua`, `data-final-fixes.lua`)

### Critical Rules
- **NEVER guess internal prototype names** (especially Space Age `autoplace-control`, `resource`, `tile`, `planet`, or `recipe` IDs). Check existence first:
  ```lua
  local proto = data.raw["autoplace-control"]["tungsten-ore"]
  if proto then
    -- safe to mutate
  end
  ```
- When modifying groups of prototypes, iterate over `data.raw[type]` rather than hardcoding lists.

### Prototype Schema Changes (1.1 → 2.0/2.1)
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
  - Rails, belts, and elevated rails use updated 2.0 prototype types (`elevated-curved-rail-a`, `elevated-half-diagonal-rail`, etc.).
- **Tech tree (`technology`):**
  - `normal` / `expensive` difficulty blocks are **REMOVED**.
  - `unit.ingredients` still uses `{pack_name, count}` pairs.
  - Space Age adds `research_trigger` as an alternative to `unit` (mutually exclusive—do not define both on the same tech).
- **Sounds:**
  - `working_sound.sound` and `mined_sound` structures changed; copy an existing vanilla/Space Age prototype with `table.deepcopy()` whenever possible instead of building sound tables from scratch.

---

## 3. Space Age (`space-age`) Specific Gotchas

- Always declare `"space-age"` in `info.json` `dependencies` if you reference planets, quality, elevated rails, or Space Age prototypes directly (or use `"? space-age"` for optional compatibility and guard with `if mods["space-age"] then` in data stage / `script.active_mods["space-age"]` in control stage).
- **Quality:** Recipes, items, and entities can have a `quality` (`LuaQualityPrototype` / string name like `"normal"`, `"uncommon"`, `"rare"`, `"epic"`, `"legendary"`). Pass `quality` when matching or inserting stacks if quality matters.
- **Surfaces vs. Planets:**
  - Each planet (Nauvis, Vulcanus, Gleba, Fulgora, Aquilo) is a `surface` tied to a `planet` prototype.
  - Space platforms are also surfaces (`surface.platform ~= nil`).
  - Always check `surface.planet` or `surface.platform` before assuming a surface is Nauvis or a walkable planet.
- **Player Surface Switching:** When a player moves between surfaces (e.g., Remote View vs. physical character travel), `player.physical_surface` may differ from `player.surface`. Use `player.physical_surface` when checking where the player's body is.

---

## 4. Logging & Quick Verification
- Use `log("message")` (writes to `factorio-current.log`) for data and runtime debugging.
- In `info.json`, set `"factorio_version": "2.0"` (or `"2.1"` if targeting 2.1-only features).
- Keep all user-facing strings in `locale/en/locale.cfg` and reference them via `{"section.key"}` LocalisedStrings.