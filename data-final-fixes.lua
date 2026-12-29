-- data-final-fixes.lua
local util = require("util")

-- Map-Gen Preset: Default base, 3x richness, 3x science expense, 1/3 time & pollution evo,
-- enemy expansion disabled.
-- Built in data-final-fixes so resource autoplace controls added by other mods are included.
local map_gen_presets = data.raw["map-gen-presets"] and data.raw["map-gen-presets"]["default"]
local base_default = map_gen_presets and map_gen_presets["default"]
if base_default then
  local preset = util.table.deepcopy(base_default)
  preset.default = nil
  preset.order = "z[me-default-3x]"

  preset.basic_settings = preset.basic_settings or {}
  preset.basic_settings.property_expression_names = {}
  preset.basic_settings.autoplace_controls = preset.basic_settings.autoplace_controls or {}

  -- Multiply richness by 3x for every resource autoplace control (base, Space Age, and modded)
  local autoplace_controls = data.raw["autoplace-control"]
  if autoplace_controls then
    for name, proto in pairs(autoplace_controls) do
      if proto.category == "resource" and proto.richness then
        local ctrl = preset.basic_settings.autoplace_controls[name]
        if not ctrl then
          preset.basic_settings.autoplace_controls[name] = { richness = 3 }
        else
          ctrl.richness = (ctrl.richness or 1) * 3
        end
      end
    end
  end

  -- 3x science expense, 1/3 time evolution, 1/3 pollution evolution, no enemy expansion
  preset.advanced_settings = preset.advanced_settings or {}
  preset.advanced_settings.difficulty_settings = {
    technology_price_multiplier = 3
  }
  preset.advanced_settings.enemy_expansion = {
    enabled = false
  }

  local map_settings = data.raw["map-settings"] and data.raw["map-settings"]["map-settings"]
  local default_evo = map_settings and map_settings.enemy_evolution
  local time_factor = (default_evo and default_evo.time_factor) or 0.000004
  local pollution_factor = (default_evo and default_evo.pollution_factor) or 0.0000009
  preset.advanced_settings.enemy_evolution = {
    time_factor = time_factor / 3,
    pollution_factor = pollution_factor / 3
  }

  map_gen_presets["me-default-3x"] = preset
end
