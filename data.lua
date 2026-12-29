-- data.lua
local util = require("util")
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
  collision_box = { { -0.7, -0.7 }, { 0.7, 0.7 } },
  selection_box = { { -1, -1 }, { 1, 1 } },
  inventory_size = 48,
  inventory_type = "with_filters_and_bar",
  gui_mode = "admins",
  picture = {
    layers = {
      {
        filename = "__base__/graphics/entity/cargo-pod/pod-corpse.png",
        priority = "extra-high",
        width = 266,
        height = 252,
        scale = 0.4
      }
    }
  },
  circuit_connector = circuit_connector_definitions and circuit_connector_definitions["chest-single"] or nil,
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