-- data-final-fixes.lua
local util = require("util")

-- Map-Gen Preset: Rail World base, 3x richness, 3x science expense, 1/3 time & pollution evo.
-- Built in data-final-fixes so resource autoplace controls added by other mods are included.
local default_presets = data.raw["map-gen-presets"] and data.raw["map-gen-presets"]["default"]
local base_rw = default_presets and default_presets["rail-world"]
if base_rw then
  local preset = util.table.deepcopy(base_rw)
  preset.order = "z[me-rail-world-3x]"

  preset.basic_settings = preset.basic_settings or {}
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

  -- 3x science expense, 1/3 time evolution, 1/3 pollution evolution
  preset.advanced_settings = preset.advanced_settings or {}
  preset.advanced_settings.difficulty_settings = preset.advanced_settings.difficulty_settings or {}
  preset.advanced_settings.difficulty_settings.technology_price_multiplier = 3

  preset.advanced_settings.enemy_evolution = preset.advanced_settings.enemy_evolution or {}
  local evo = preset.advanced_settings.enemy_evolution
  local map_settings = data.raw["map-settings"] and data.raw["map-settings"]["map-settings"]
  local default_evo = map_settings and map_settings.enemy_evolution
  -- Scale on top of Rail World (time_factor = 0.000002 / UI 20, pollution_factor = 0.0000009 / UI 9)
  local time_factor = evo.time_factor or (default_evo and default_evo.time_factor)
  local pollution_factor = evo.pollution_factor or (default_evo and default_evo.pollution_factor)
  if time_factor then
    evo.time_factor = time_factor / 3
  end
  if pollution_factor then
    evo.pollution_factor = pollution_factor / 3
  end

  default_presets["me-rail-world-3x"] = preset
end
