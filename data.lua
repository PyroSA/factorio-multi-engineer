-- data.lua
local sounds = require("__base__.prototypes.entity.sounds")

-- 1. Custom Input Hotkey
data:extend({
  {
    type = "custom-input",
    name = "me-toggle-switcher",
    key_sequence = "CONTROL + ALT + E",
    consuming = "none",
    order = "a"
  }
})

-- 2. Linked Crashed Pod (cross-surface shared inventory, pickable, indestructible)
local pod_entity = {
  type = "linked-container",
  name = "me-linked-crashed-pod",
  icon = "__base__/graphics/icons/crash-site-chest.png",
  icon_size = 64,
  flags = {
    "placeable-player",
    "player-creation",
    "not-flammable",
    "no-copy-paste"
  },
  minable = { mining_time = 0.4, result = "me-linked-crashed-pod" },
  max_health = 100000,
  corpse = "small-remnants",
  open_sound = sounds.metallic_chest_open,
  close_sound = sounds.metallic_chest_close,
  collision_box = { { -0.35, -0.35 }, { 0.35, 0.35 } },
  selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
  inventory_size = 48,
  inventory_type = "with_filters_and_bar",
  gui_mode = "admins",
  picture = {
    layers = {
      {
        filename = "__base__/graphics/entity/crash-site-chests/crash-site-chest-1.png",
        priority = "extra-high",
        width = 120,
        height = 76,
        shift = util.by_pixel(2, 8),
        scale = 0.5
      },
      {
        filename = "__base__/graphics/entity/crash-site-chests/crash-site-chest-1-shadow.png",
        priority = "extra-high",
        width = 210,
        height = 128,
        shift = util.by_pixel(-2, 3),
        draw_as_shadow = true,
        scale = 0.5
      }
    }
  },
  circuit_connector = circuit_connector_definitions["chest-single"],
  circuit_wire_max_distance = default_circuit_wire_max_distance,
  default_empty_slots_signal = { type = "virtual", name = "signal-E" }
}

local pod_item = {
  type = "item",
  name = "me-linked-crashed-pod",
  icon = "__base__/graphics/icons/crash-site-chest.png",
  icon_size = 64,
  subgroup = "storage",
  order = "z[me-linked-crashed-pod]",
  place_result = "me-linked-crashed-pod",
  stack_size = 10
}

data:extend({ pod_entity, pod_item })

-- 2b. Vanilla cargo-pod sprites for the first-landing drop animation
local function make_cargo_pod_sprite(name, path, extra)
  local s = util.sprite_load(path, extra)
  s.type = "sprite"
  s.name = name
  return s
end

data:extend({
  make_cargo_pod_sprite("me-cargo-pod", "__base__/graphics/entity/cargo-pod/pod-static-detached", {
    priority = "medium",
    scale = 0.5
  }),
  make_cargo_pod_sprite("me-cargo-pod-shadow", "__base__/graphics/entity/cargo-pod/pod-static-shadow", {
    priority = "medium",
    scale = 0.5,
    draw_as_shadow = true
  })
})

-- 3. Map-Gen Preset: Rail World base, 3x richness, 3x science expense, 1/3 time & pollution evo
local base_rw = data.raw["map-gen-presets"]["default"]["rail-world"]
if base_rw then
  local preset = table.deepcopy(base_rw)
  preset.order = "z[me-rail-world-3x]"

  preset.basic_settings = preset.basic_settings or {}
  preset.basic_settings.autoplace_controls = preset.basic_settings.autoplace_controls or {}

  -- Multiply richness by 3x for every resource autoplace control (base, Space Age, and modded)
  for name, proto in pairs(data.raw["autoplace-control"]) do
    if proto.category == "resource" and proto.richness then
      local ctrl = preset.basic_settings.autoplace_controls[name]
      if not ctrl then
        preset.basic_settings.autoplace_controls[name] = { richness = 3 }
      else
        ctrl.richness = (ctrl.richness or 1) * 3
      end
    end
  end

  -- 3x science expense, 1/3 time evolution, 1/3 pollution evolution
  preset.advanced_settings = preset.advanced_settings or {}
  preset.advanced_settings.difficulty_settings = preset.advanced_settings.difficulty_settings or {}
  preset.advanced_settings.difficulty_settings.technology_price_multiplier = 3

  preset.advanced_settings.enemy_evolution = preset.advanced_settings.enemy_evolution or {}
  local evo = preset.advanced_settings.enemy_evolution
  local default_evo = data.raw["map-settings"]["map-settings"].enemy_evolution
  -- Scale on top of Rail World (time_factor = 0.000002 / UI 20, pollution_factor = 0.0000009 / UI 9)
  evo.time_factor = (evo.time_factor or default_evo.time_factor) / 3
  evo.pollution_factor = (evo.pollution_factor or default_evo.pollution_factor) / 3

  data.raw["map-gen-presets"]["default"]["me-rail-world-3x"] = preset
end