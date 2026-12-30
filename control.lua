-- control.lua
local mod_gui = require("mod-gui")

-- ============================================================================
-- Configuration
-- ============================================================================
local CONFIG = {
  PARK_AND_FREEZE = true,
  STASH_DEFENSE_LASERS = true,
  LANDING_ANIMATION = "pod", -- "pod" | "none"
  COPY_STARTING_LOADOUT = true,
  USE_FALLBACK_IF_NO_SNAPSHOT = true,

  -- Drop-pod animation timing (ticks)
  IMPACT_TICK = 95,
  END_TICK = 145
}

local PLANETS = {
  { name = "nauvis",   label = "Nauvis" },
  { name = "vulcanus", label = "Vulcanus" },
  { name = "fulgora",  label = "Fulgora" },
  { name = "gleba",    label = "Gleba" },
  { name = "aquilo",   label = "Aquilo" }
}

local PLANET_BY_NAME = {}
for _, p in ipairs(PLANETS) do PLANET_BY_NAME[p.name] = p end

local UI_BUTTON_NAME = "me_toggle_button"
local UI_FRAME_NAME = "me_switcher_frame"
local UI_PLANET_BTN_PREFIX = "me_planet_btn_"
local GLEBA_CONFIRM_FRAME_NAME = "me_gleba_confirm_frame"
local GLEBA_CONFIRM_ACCEPT_NAME = "me_gleba_confirm_accept"
local GLEBA_CONFIRM_CANCEL_NAME = "me_gleba_confirm_cancel"
local LINK_ID_OFFSET = 10000
local LANDING_REVEAL_CHUNK_RADIUS = 15
local LANDING_REVEAL_SECTOR_TICKS = 25

-- ============================================================================
-- Storage Initialization
-- ============================================================================
local function ensure_storage()
  storage.player_engineers        = storage.player_engineers        or {}
  storage.gui_open                = storage.gui_open                or {}
  storage.parked_tags             = storage.parked_tags             or {}
  storage.landing_anims           = storage.landing_anims           or {}
  storage.stashed_defenses        = storage.stashed_defenses        or {}
  storage.starting_loadouts       = storage.starting_loadouts       or {}
  storage.awaiting_initial_loadout = storage.awaiting_initial_loadout or {}
  storage.snapshot_due            = storage.snapshot_due            or {}
  storage.linked_pods_spawned     = storage.linked_pods_spawned     or {}
  storage.saved_roboport_enabled  = storage.saved_roboport_enabled  or {}
  storage.gleba_confirmation_done = storage.gleba_confirmation_done or {}
  storage.respawn_origins         = storage.respawn_origins         or {}
  storage.linked_pods_pending     = storage.linked_pods_pending     or {}
  storage.landing_reveals         = storage.landing_reveals         or {}
  storage.next_landing_reveal_id  = storage.next_landing_reveal_id  or 0
  storage.initial_reveals_started = storage.initial_reveals_started or {}
end

local function ptable(t, k)
  if not t[k] then t[k] = {} end
  return t[k]
end

local function find_engineer_slot(player_index, char)
  if not (char and char.valid) then return nil end
  local engineers = storage.player_engineers[player_index]
  if not engineers then return nil end
  for slot_name, stored in pairs(engineers) do
    if stored == char then return slot_name end
  end
  return nil
end

local function get_or_adopt_engineer_slot(player_index, char, preferred_slot)
  local existing_slot = find_engineer_slot(player_index, char)
  if existing_slot then return existing_slot end
  if not (char and char.valid and preferred_slot and PLANET_BY_NAME[preferred_slot]) then return nil end
  local engineers = ptable(storage.player_engineers, player_index)
  local existing = engineers[preferred_slot]
  if existing and existing.valid then return nil end
  engineers[preferred_slot] = char
  return preferred_slot
end

-- ============================================================================
-- Helpers
-- ============================================================================
local function get_player_character(player)
  if not (player and player.valid) then return nil end
  local char = player.character or player.cutscene_character
  if char and char.valid then return char end
  return nil
end

local function find_physical_engineer(player)
  local char = get_player_character(player)
  if char then return char end
  if not (player and player.valid) then return nil end
  if player.physical_controller_type ~= defines.controllers.character then return nil end
  local surface = player.physical_surface
  local engineers = storage.player_engineers and storage.player_engineers[player.index]
  if not (surface and surface.valid and engineers) then return nil end
  for _, stored in pairs(engineers) do
    if stored and stored.valid and stored.surface == surface and stored.destructible then
      return stored
    end
  end
  return nil
end

local function restore_player_force(player)
  if not (player and player.valid) then return nil end
  local force = player.force
  if force == game.forces.neutral then
    local char = player.character or player.cutscene_character
    local char_force = char and char.valid and char.force or nil
    if not (char_force and char_force.valid and char_force ~= game.forces.neutral)
      and storage.player_engineers and storage.player_engineers[player.index] then
      for _, stored in pairs(storage.player_engineers[player.index]) do
        if stored and stored.valid and stored.force and stored.force.valid
          and stored.force ~= game.forces.neutral then
          char_force = stored.force
          break
        end
      end
    end
    if char_force and char_force.valid and char_force ~= game.forces.neutral then
      force = char_force
    else
      force = game.forces.player
    end
    if force and force.valid then
      player.force = force
      if char and char.valid and char.force == game.forces.neutral then
        char.force = force
      end
    end
  end
  if force and force.valid then return force end
  return nil
end

local planet_sprite_cache = {}
local function get_planet_sprite(planet_name)
  local cached = planet_sprite_cache[planet_name]
  if cached then return cached end
  local sprite = "utility/questionmark"
  local sp1 = "space-location/" .. planet_name
  if helpers.is_valid_sprite_path(sp1) then
    sprite = sp1
  else
    local sp2 = "planet/" .. planet_name
    if helpers.is_valid_sprite_path(sp2) then
      sprite = sp2
    end
  end
  planet_sprite_cache[planet_name] = sprite
  return sprite
end

local function get_evolution_tooltip(planet_name)
  if planet_name == "vulcanus" then
    return { "gui.me-enemies-vulcanus" }
  elseif planet_name == "fulgora" or planet_name == "aquilo" then
    return { "gui.me-enemies-none" }
  end

  local surface = game.surfaces[planet_name]
  if not (surface and surface.valid) then
    return { "gui.me-evolution-not-started" }
  end

  local force = game.forces.enemy
  if not (force and force.valid) then
    return { "gui.me-evolution-not-started" }
  end

  local total_factor = force.get_evolution_factor(surface)
  local function contribution_share(contribution)
    if total_factor <= 0 then return "0" end
    return string.format("%.0f", contribution / total_factor * 100)
  end

  local total = string.format("%.1f", total_factor * 100)
  local t_pct = contribution_share(force.get_evolution_factor_by_time(surface))
  local p_pct = contribution_share(force.get_evolution_factor_by_pollution(surface))
  local s_pct = contribution_share(force.get_evolution_factor_by_killing_spawners(surface))

  if planet_name == "gleba" then
    return { "gui.me-evolution-gleba", total, t_pct, p_pct, s_pct }
  end
  return { "gui.me-evolution-standard", total, t_pct, p_pct, s_pct }
end

local function unlock_planet_discovery(force, planet_name)
  if not (force and force.valid and PLANET_BY_NAME[planet_name]) then return end
  local discovery = force.technologies["planet-discovery-" .. planet_name]
  if discovery and discovery.valid and not discovery.researched then
    discovery.researched = true
  end
  if planet_name == "fulgora" then
    local ice_melting = force.technologies["ice-melting"]
    if ice_melting and ice_melting.valid and not ice_melting.researched then
      ice_melting.researched = true
    end
    local ice_melting_recipe = force.recipes["ice-melting"]
    if ice_melting_recipe and ice_melting_recipe.valid and not ice_melting_recipe.enabled then
      ice_melting_recipe.enabled = true
    end
  end
end

local function ensure_force_technologies(force)
  if not (force and force.valid) then return end
  local visited = {}

  for pi, by_planet in pairs(storage.player_engineers) do
    local player = game.get_player(pi)
    if player and player.valid and player.force == force then
      for slot_name, char in pairs(by_planet) do
        if PLANET_BY_NAME[slot_name] then
          visited[slot_name] = true
        end
        if char and char.valid and char.force == force then
          local surf = char.surface
          if surf and surf.valid and PLANET_BY_NAME[surf.name] then
            visited[surf.name] = true
          end
        end
      end
    end
  end

  for _, player in pairs(force.players) do
    if player and player.valid then
      local surf = player.physical_surface
      if surf and surf.valid and PLANET_BY_NAME[surf.name] then
        visited[surf.name] = true
      end
    end
  end

  for key in pairs(storage.linked_pods_spawned) do
    local force_name, surface_name = key:match("^(.*):([^:]+)$")
    if force_name == force.name and PLANET_BY_NAME[surface_name] then
      visited[surface_name] = true
    end
  end

  for _, anim in pairs(storage.landing_anims) do
    if anim.force_name == force.name and PLANET_BY_NAME[anim.planet_name] then
      visited[anim.planet_name] = true
    end
  end

  -- If Fulgora is already discovered, make sure ice-melting stays available
  local fulgora_tech = force.technologies["planet-discovery-fulgora"]
  if fulgora_tech and fulgora_tech.valid and fulgora_tech.researched then
    visited["fulgora"] = true
  end

  for planet_name in pairs(visited) do
    unlock_planet_discovery(force, planet_name)
  end
end

local function ensure_all_required_technologies()
  for _, force in pairs(game.forces) do
    if force and force.valid then
      ensure_force_technologies(force)
    end
  end
end

local function ensure_surface(planet_name, force)
  local surface = game.surfaces[planet_name]
  if not (surface and surface.valid) then
    local planet = game.planets[planet_name]
    if not planet then return nil end
    local ok, created = pcall(function() return planet.create_surface() end)
    if not ok then
      log("Multi-Engineer: failed to create surface for " .. planet_name .. ": " .. tostring(created))
      return nil
    end
    surface = created
  end
  if not (surface and surface.valid) then return nil end
  if force and force.valid then
    unlock_planet_discovery(force, planet_name)
    if not force.is_space_location_unlocked(planet_name) then
      pcall(function() force.unlock_space_location(planet_name) end)
    end
  end
  return surface
end

local function find_spawn_position(surface)
  local center = { x = 0, y = 0 }
  local attempts = {
    { chunks = 3, search = 48,  step = 1 },
    { chunks = 5, search = 96,  step = 1 },
    { chunks = 8, search = 160, step = 2 }
  }
  for _, att in ipairs(attempts) do
    surface.request_to_generate_chunks(center, att.chunks)
    surface.force_generate_chunk_requests()
    local pos = surface.find_non_colliding_position("character", center, att.search, att.step)
    if pos then return pos end
  end
  log("Multi-Engineer: could not find non-colliding spawn position on " .. surface.name .. ".")
  return nil
end

local function try_create_character(surface, pos, force)
  if not (surface and surface.valid and pos and force and force.valid) then return nil end
  local ok, char = pcall(function()
    return surface.create_entity({
      name = "character",
      position = pos,
      force = force
    })
  end)
  if not ok then
    log("Multi-Engineer: character creation error on " .. surface.name .. ": " .. tostring(char))
    return nil
  end
  if char and char.valid then return char end
  return nil
end

-- ============================================================================
-- Linked Crashed Pod (cross-surface shared inventory)
-- ============================================================================
local function get_link_id(force)
  if not (force and force.valid) then return nil end
  return LINK_ID_OFFSET + force.index
end

local function configure_linked_pod(pod)
  if not (pod and pod.valid and pod.name == "me-linked-crashed-pod") then return end
  pod.destructible = false
  local behavior = pod.get_or_create_control_behavior()
  if behavior and behavior.valid then
    behavior.read_contents = true
  end
  if pod.force and pod.force.valid then
    pod.link_id = get_link_id(pod.force)
  end
end

local function normalize_linked_pods()
  for _, surface in pairs(game.surfaces) do
    if surface.valid then
      for _, pod in ipairs(surface.find_entities_filtered({ name = "me-linked-crashed-pod" })) do
        configure_linked_pod(pod)
      end
    end
  end
end

local function mark_existing_linked_pod(surface, force, key)
  local pods = surface.find_entities_filtered({
    name = "me-linked-crashed-pod",
    force = force,
    limit = 1
  })
  local pod = pods and pods[1]
  if not (pod and pod.valid) then return false end
  configure_linked_pod(pod)
  storage.linked_pods_spawned[key] = true
  storage.linked_pods_pending[key] = nil
  return true
end

local function try_place_linked_pod(surface, force, origin, radius)
  local pos = surface.find_non_colliding_position("me-linked-crashed-pod", origin, radius, 1)
  if not pos then return false end
  local ok, pod = pcall(function()
    return surface.create_entity({
      name = "me-linked-crashed-pod",
      position = pos,
      force = force,
      raise_built = false
    })
  end)
  if not (ok and pod and pod.valid) then return false end
  configure_linked_pod(pod)
  return true
end

local function spawn_linked_pod_on_surface(surface, force, near_pos)
  if not (surface and surface.valid and force and force.valid) then return end
  local key = force.name .. ":" .. surface.name
  if storage.linked_pods_spawned[key] then return end
  if mark_existing_linked_pod(surface, force, key) then return end

  local origin = near_pos or { x = 0, y = 0 }
  if try_place_linked_pod(surface, force, origin, 24)
    or try_place_linked_pod(surface, force, origin, 48) then
    storage.linked_pods_spawned[key] = true
    storage.linked_pods_pending[key] = nil
    return
  end

  if not storage.linked_pods_pending[key] then
    log("Multi-Engineer: could not find space for linked pod on " .. surface.name .. "; will retry later.")
    storage.linked_pods_pending[key] = {
      force_name = force.name,
      surface_name = surface.name,
      near_pos = { x = origin.x, y = origin.y },
      attempts = 0
    }
  end
end

local LINKED_POD_MAX_RETRIES = 20
local function retry_pending_linked_pods()
  if not storage.linked_pods_pending then return end
  for key, pending in pairs(storage.linked_pods_pending) do
    local force = game.forces[pending.force_name]
    local surface = game.surfaces[pending.surface_name]
    if not (force and force.valid and surface and surface.valid)
      or storage.linked_pods_spawned[key] then
      storage.linked_pods_pending[key] = nil
    elseif not mark_existing_linked_pod(surface, force, key) then
      pending.attempts = (pending.attempts or 0) + 1
      local origin = pending.near_pos or { x = 0, y = 0 }
      local radius = math.min(48 + pending.attempts * 16, 256)
      if try_place_linked_pod(surface, force, origin, radius) then
        storage.linked_pods_spawned[key] = true
        storage.linked_pods_pending[key] = nil
      elseif pending.attempts >= LINKED_POD_MAX_RETRIES then
        log("Multi-Engineer: giving up linked pod placement on " .. pending.surface_name .. " after retries.")
        storage.linked_pods_pending[key] = nil
      end
    end
  end
end

-- ============================================================================
-- Starting Loadout Snapshotting & Cloning
-- ============================================================================
local function snapshot_loadout(player, char)
  if not (char and char.valid) then return nil end
  local data = { guns = {}, ammo = {}, main = {}, armor = nil }

  -- Armor + equipment grid
  local armor_inv = char.get_inventory(defines.inventory.character_armor)
  if armor_inv and armor_inv.valid and not armor_inv.is_empty() then
    local stack = armor_inv[1]
    if stack and stack.valid_for_read then
      data.armor = {
        name = stack.name,
        quality = stack.quality and stack.quality.name or "normal",
        equipment = {}
      }
      if stack.grid and stack.grid.valid then
        for _, eq in pairs(stack.grid.equipment) do
          if eq and eq.valid then
            table.insert(data.armor.equipment, {
              name = eq.name,
              quality = eq.quality and eq.quality.name or "normal",
              position = { x = eq.position.x, y = eq.position.y },
              energy = eq.energy
            })
          end
        end
      end
    end
  end

  local function capture_inv(inv_id, target)
    local inv = char.get_inventory(inv_id)
    if not (inv and inv.valid) then return end
    for i = 1, #inv do
      local s = inv[i]
      if s and s.valid_for_read then
        if not (s.is_blueprint or s.is_blueprint_book or s.is_deconstruction_item or s.is_upgrade_item) then
          table.insert(target, {
            name = s.name,
            count = s.count,
            quality = s.quality and s.quality.name or "normal"
          })
        end
      end
    end
  end

  capture_inv(defines.inventory.character_guns, data.guns)
  capture_inv(defines.inventory.character_ammo, data.ammo)
  capture_inv(defines.inventory.character_main, data.main)

  storage.starting_loadouts[player.index] = data
  player.print({ "message.me-loadout-saved" })
  return data
end

local function apply_fallback_kit(char)
  local items = {
    { name = "pistol", count = 1 },
    { name = "firearm-magazine", count = 10 },
    { name = "iron-plate", count = 8 },
    { name = "wood", count = 1 },
    { name = "burner-mining-drill", count = 1 },
    { name = "stone-furnace", count = 1 }
  }
  for _, it in ipairs(items) do
    char.insert(it)
  end
end

local function apply_loadout(player, char)
  if not (char and char.valid) then return end
  if not CONFIG.COPY_STARTING_LOADOUT then return end

  local data = storage.starting_loadouts[player.index]
  if not data then
    if CONFIG.USE_FALLBACK_IF_NO_SNAPSHOT then
      apply_fallback_kit(char)
    end
    return
  end

  -- Equip armor first so bonus inventory slots exist
  if data.armor then
    local armor_inv = char.get_inventory(defines.inventory.character_armor)
    if armor_inv and armor_inv.valid then
      armor_inv.insert({ name = data.armor.name, count = 1, quality = data.armor.quality })
      local stack = armor_inv[1]
      if stack and stack.valid_for_read and stack.grid and stack.grid.valid then
        for _, eq_data in ipairs(data.armor.equipment) do
          local eq = stack.grid.put({
            name = eq_data.name,
            quality = eq_data.quality,
            position = eq_data.position
          })
          if eq and eq.valid and eq_data.energy then
            eq.energy = math.min(eq_data.energy, eq.max_energy)
          end
        end
      end
    end
  end

  local function insert_list(inv_id, list)
    local inv = char.get_inventory(inv_id)
    if not (inv and inv.valid) then return end
    for _, it in ipairs(list) do
      local stack = { name = it.name, count = it.count, quality = it.quality }
      local inserted = inv.insert(stack)
      local remaining = it.count - inserted
      if remaining > 0 then
        stack.count = remaining
        remaining = remaining - char.insert(stack)
      end
      if remaining > 0 then
        stack.count = remaining
        char.surface.spill_item_stack({
          position = char.position,
          stack = stack,
          enable_looted = true,
          force = char.force
        })
      end
    end
  end

  insert_list(defines.inventory.character_guns, data.guns)
  insert_list(defines.inventory.character_ammo, data.ammo)
  insert_list(defines.inventory.character_main, data.main)
end

-- ============================================================================
-- Stashing / Restoring Defense Lasers
-- ============================================================================
local function stash_defenses(player_index, planet_name, char)
  if not (CONFIG.STASH_DEFENSE_LASERS and char and char.valid) then return end
  local armor_inv = char.get_inventory(defines.inventory.character_armor)
  if not (armor_inv and armor_inv.valid and not armor_inv.is_empty()) then return end
  local stack = armor_inv[1]
  if not (stack and stack.valid_for_read and stack.grid and stack.grid.valid) then return end

  local stashed = {}
  local to_remove = {}
  for _, eq in pairs(stack.grid.equipment) do
    if eq and eq.valid and eq.type == "active-defense-equipment" then
      table.insert(stashed, {
        name = eq.name,
        quality = eq.quality and eq.quality.name or "normal",
        position = { x = eq.position.x, y = eq.position.y },
        energy = eq.energy
      })
      table.insert(to_remove, eq)
    end
  end

  for _, eq in ipairs(to_remove) do
    stack.grid.take({ equipment = eq })
  end

  if #stashed > 0 then
    ptable(storage.stashed_defenses, player_index)[planet_name] = stashed
  end
end

local function restore_defenses(player_index, planet_name, char)
  local by_planet = storage.stashed_defenses[player_index]
  if not (by_planet and by_planet[planet_name] and char and char.valid) then return end
  local stashed = by_planet[planet_name]
  by_planet[planet_name] = nil

  local armor_inv = char.get_inventory(defines.inventory.character_armor)
  local grid = nil
  if armor_inv and armor_inv.valid and not armor_inv.is_empty() then
    local stack = armor_inv[1]
    if stack and stack.valid_for_read then grid = stack.grid end
  end

  for _, eq_data in ipairs(stashed) do
    local placed = nil
    if grid and grid.valid then
      placed = grid.put({ name = eq_data.name, quality = eq_data.quality, position = eq_data.position })
      if not placed then
        placed = grid.put({ name = eq_data.name, quality = eq_data.quality })
      end
      if placed and placed.valid and eq_data.energy then
        placed.energy = math.min(eq_data.energy, placed.max_energy)
      end
    end
    if not placed then
      local inserted = char.insert({ name = eq_data.name, count = 1, quality = eq_data.quality })
      if inserted == 0 then
        char.surface.spill_item_stack({
          position = char.position,
          stack = { name = eq_data.name, count = 1, quality = eq_data.quality },
          enable_looted = true,
          force = char.force
        })
      end
    end
  end
end

-- ============================================================================
-- Parking Tags
-- ============================================================================
local function remove_parked_tag(player_index, planet_name)
  local tags = storage.parked_tags[player_index]
  if tags and tags[planet_name] then
    if tags[planet_name].valid then tags[planet_name].destroy() end
    tags[planet_name] = nil
  end
end

local function clear_engineer_slot(player_index, slot_name)
  local engineers = storage.player_engineers[player_index]
  if engineers then
    engineers[slot_name] = nil
    if not next(engineers) then storage.player_engineers[player_index] = nil end
  end
  remove_parked_tag(player_index, slot_name)
  local saved = storage.saved_roboport_enabled[player_index]
  if saved then
    saved[slot_name] = nil
    if not next(saved) then storage.saved_roboport_enabled[player_index] = nil end
  end
  local stashed = storage.stashed_defenses[player_index]
  if stashed then
    stashed[slot_name] = nil
    if not next(stashed) then storage.stashed_defenses[player_index] = nil end
  end
end

local function normalize_engineer_slots(player_index)
  local engineers = storage.player_engineers[player_index]
  if not engineers then return end
  local seen = {}
  local to_clear = {}
  for _, p in ipairs(PLANETS) do
    local char = engineers[p.name]
    if char then
      if not char.valid then
        to_clear[p.name] = true
      elseif seen[char] then
        to_clear[p.name] = true
      else
        seen[char] = p.name
      end
    end
  end
  for slot_name, char in pairs(engineers) do
    if not PLANET_BY_NAME[slot_name] then
      to_clear[slot_name] = true
    elseif char and char.valid and seen[char] and seen[char] ~= slot_name then
      to_clear[slot_name] = true
    end
  end
  for slot_name in pairs(to_clear) do
    clear_engineer_slot(player_index, slot_name)
  end
end

local function add_parked_tag(player, planet_name, char, force)
  remove_parked_tag(player.index, planet_name)
  local pdata = PLANET_BY_NAME[planet_name]
  local label = "Parked (" .. (pdata and pdata.label or planet_name) .. ")"
  local tag = force.add_chart_tag(char.surface, {
    position = char.position,
    text = label,
    icon = { type = "entity", name = "character" }
  })
  if tag then
    ptable(storage.parked_tags, player.index)[planet_name] = tag
  end
end

-- ============================================================================
-- Park / Unpark
-- ============================================================================
local function park_character(player, planet_name, char, force)
  if not (char and char.valid) then return end
  if CONFIG.PARK_AND_FREEZE then
    char.destructible = false
    char.operable = false

    local saved = ptable(storage.saved_roboport_enabled, player.index)
    if saved[planet_name] == nil then
      saved[planet_name] = char.allow_dispatching_robots
    end
    char.allow_dispatching_robots = false
  end
  stash_defenses(player.index, planet_name, char)
  add_parked_tag(player, planet_name, char, force)
end

local function unpark_character(player, planet_name, char, force)
  if not (char and char.valid) then return end
  char.destructible = true
  char.operable = true
  char.force = force

  local saved = storage.saved_roboport_enabled[player.index]
  if saved and saved[planet_name] ~= nil then
    char.allow_dispatching_robots = saved[planet_name]
    saved[planet_name] = nil
    if not next(saved) then storage.saved_roboport_enabled[player.index] = nil end
  end

  remove_parked_tag(player.index, planet_name)
  restore_defenses(player.index, planet_name, char)
end

-- ============================================================================
-- UI (mod_gui)
-- ============================================================================
local function update_switcher_ui(player)
  if not (player and player.valid) then return end
  local frame_flow = mod_gui.get_frame_flow(player)
  local frame = frame_flow[UI_FRAME_NAME]
  local is_open = storage.gui_open[player.index]

  if not is_open then
    if frame and frame.valid then frame.destroy() end
    return
  end

  if not (frame and frame.valid) then
    frame = frame_flow.add({
      type = "frame",
      name = UI_FRAME_NAME,
      direction = "horizontal",
      style = mod_gui.frame_style
    })
  end

  local active_planet = find_engineer_slot(player.index, find_physical_engineer(player))
    or (player.physical_surface and player.physical_surface.name)
    or nil
  for _, p in ipairs(PLANETS) do
    local bname = UI_PLANET_BTN_PREFIX .. p.name
    local btn = frame[bname]
    local loc_proto = prototypes.space_location[p.name]
    local loc_name = (loc_proto and loc_proto.localised_name) or p.label
    local caption = { "", "[img=" .. get_planet_sprite(p.name) .. "] ", loc_name }
    local tooltip = get_evolution_tooltip(p.name)
    local toggled = (active_planet == p.name)

    if btn and btn.valid then
      btn.tooltip = tooltip
      if btn.toggled ~= toggled then btn.toggled = toggled end
    else
      frame.add({
        type = "button",
        name = bname,
        caption = caption,
        tooltip = tooltip,
        toggled = toggled,
        style = mod_gui.button_style
      })
    end
  end
end

local function build_toggle_button(player)
  if not (player and player.valid) then return end
  local button_flow = mod_gui.get_button_flow(player)
  local btn = button_flow[UI_BUTTON_NAME]
  if not (btn and btn.valid) then
    button_flow.add({
      type = "sprite-button",
      name = UI_BUTTON_NAME,
      sprite = "entity/character",
      tooltip = { "gui.me-toggle-button-tooltip" },
      style = mod_gui.button_style
    })
  end
end

-- ============================================================================
-- Drop-Pod First-Landing Animation
-- ============================================================================
local function attach_to_character(player, char)
  if not (player and player.valid and char and char.valid) then return end
  -- Detach first so teleport only moves the camera, never the previous planet's engineer
  if player.controller_type ~= defines.controllers.spectator then
    player.set_controller({ type = defines.controllers.spectator })
  end
  if player.surface ~= char.surface then
    player.teleport(char.position, char.surface)
  end
  player.set_controller({ type = defines.controllers.character, character = char })
end

local function cleanup_landing_rendering(anim)
  if anim.pod_obj and anim.pod_obj.valid then anim.pod_obj.destroy() end
  if anim.shadow_obj and anim.shadow_obj.valid then anim.shadow_obj.destroy() end
end

local function restore_previous_engineer(player_index, anim)
  local player = game.get_player(player_index)
  local char = anim.previous_char
  local slot_name = anim.previous_slot
  if not (player and player.valid and char and char.valid and slot_name) then return end
  local force = game.forces[anim.force_name] or restore_player_force(player)
  if not (force and force.valid) then
    force = restore_player_force(player)
  end
  if not (force and force.valid) then return end
  unpark_character(player, slot_name, char, force)
  attach_to_character(player, char)
  update_switcher_ui(player)
end

local function abort_landing_anim(player_index, anim)
  cleanup_landing_rendering(anim)
  storage.landing_anims[player_index] = nil
  restore_previous_engineer(player_index, anim)
end

local function finish_landing_anim(player_index, anim)
  local player = game.get_player(player_index)
  if not (player and player.valid) then return false end
  local force = game.forces[anim.force_name] or restore_player_force(player)
  if not (force and force.valid) then
    abort_landing_anim(player_index, anim)
    return false
  end
  local surface = game.surfaces[anim.planet_name]
  if not (surface and surface.valid) then
    abort_landing_anim(player_index, anim)
    return false
  end

  local engineers = ptable(storage.player_engineers, player.index)
  local existing = engineers[anim.planet_name]
  if existing and existing.valid then
    -- Never overwrite an engineer already spawned for this origin.
    cleanup_landing_rendering(anim)
    storage.landing_anims[player_index] = nil
    unpark_character(player, anim.planet_name, existing, force)
    attach_to_character(player, existing)
    update_switcher_ui(player)
    return true
  end

  local pos = anim.pos
  local char = try_create_character(surface, pos, force)
  if not (char and char.valid) then
    local retry_pos = surface.find_non_colliding_position("character", anim.pos, 24, 1)
      or surface.find_non_colliding_position("character", anim.pos, 48, 1)
    if retry_pos then
      char = try_create_character(surface, retry_pos, force)
      if char and char.valid then pos = retry_pos end
    end
  end
  if not (char and char.valid) then
    log("Multi-Engineer: failed to create landed engineer on " .. anim.planet_name .. "; restoring previous engineer.")
    abort_landing_anim(player_index, anim)
    return false
  end

  cleanup_landing_rendering(anim)
  storage.landing_anims[player_index] = nil
  engineers[anim.planet_name] = char
  apply_loadout(player, char)
  attach_to_character(player, char)
  spawn_linked_pod_on_surface(surface, force, pos)
  update_switcher_ui(player)
  return true
end

local function start_pod_landing(player, planet_name, surface, pos, force, previous_char, previous_slot)
  local start_h = 45
  local anim = {
    planet_name = planet_name,
    force_name = force.name,
    pos = pos,
    start_tick = game.tick,
    impacted = false,
    previous_char = previous_char,
    previous_slot = previous_slot
  }
  storage.landing_anims[player.index] = anim

  -- Detach from any previous planet's character first so teleport only moves the camera
  if player.controller_type ~= defines.controllers.spectator then
    player.set_controller({ type = defines.controllers.spectator })
  end
  player.teleport(pos, surface)
  player.set_controller({
    type = defines.controllers.cutscene,
    waypoints = { { position = pos, transition_time = CONFIG.END_TICK, time_to_wait = 0, zoom = 1.2 } }
  })
  anim.shadow_obj = rendering.draw_sprite({
    sprite = "me-cargo-pod-shadow",
    target = { x = pos.x + start_h * 0.45, y = pos.y + start_h * 0.1 },
    surface = surface,
    x_scale = 0.4,
    y_scale = 0.4,
    render_layer = "object"
  })
  anim.pod_obj = rendering.draw_sprite({
    sprite = "me-cargo-pod",
    target = { x = pos.x, y = pos.y - start_h },
    surface = surface,
    render_layer = "air-object"
  })
end

local function build_landing_reveal_offsets(radius)
  local offsets = {}
  local r2 = radius * radius
  for dx = -radius, radius do
    for dy = -radius, radius do
      local d2 = dx * dx + dy * dy
      if d2 <= r2 then
        offsets[#offsets + 1] = { x = dx, y = dy, d = d2 }
      end
    end
  end
  table.sort(offsets, function(a, b)
    if a.d ~= b.d then return a.d < b.d end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  for _, o in ipairs(offsets) do o.d = nil end
  return offsets
end

local function advance_landing_reveal(id, sweep)
  local force = game.forces[sweep.force_name]
  local surface = game.surfaces[sweep.surface_name]
  if not (force and force.valid and surface and surface.valid) then
    storage.landing_reveals[id] = nil
    return
  end
  local offset = sweep.offsets[sweep.next_index]
  if not offset then
    storage.landing_reveals[id] = nil
    return
  end
  local chunk_x = sweep.center_chunk.x + offset.x
  local chunk_y = sweep.center_chunk.y + offset.y
  local x1 = chunk_x * 32
  local y1 = chunk_y * 32
  local ok, err = pcall(function()
    force.chart(surface, {
      { x1, y1 },
      { x1 + 31.9, y1 + 31.9 }
    })
  end)
  if not ok then
    log("Multi-Engineer: landing reveal chart failed on " .. sweep.surface_name .. ": " .. tostring(err))
    storage.landing_reveals[id] = nil
    return
  end
  sweep.next_index = sweep.next_index + 1
  if sweep.next_index > #sweep.offsets then
    storage.landing_reveals[id] = nil
  else
    sweep.next_tick = game.tick + LANDING_REVEAL_SECTOR_TICKS
  end
end

local function start_landing_reveal(force, surface, pos)
  if not (force and force.valid and surface and surface.valid and pos) then return end
  storage.next_landing_reveal_id = (storage.next_landing_reveal_id or 0) + 1
  local id = storage.next_landing_reveal_id
  local sweep = {
    force_name = force.name,
    surface_name = surface.name,
    center_chunk = {
      x = math.floor(pos.x / 32),
      y = math.floor(pos.y / 32)
    },
    offsets = build_landing_reveal_offsets(LANDING_REVEAL_CHUNK_RADIUS),
    next_index = 1,
    next_tick = game.tick
  }
  storage.landing_reveals[id] = sweep
  advance_landing_reveal(id, sweep)
end

local function register_initial_character(player, char)
  if not (player and player.valid and char and char.valid) then return end
  local pname = char.surface and char.surface.name or nil
  if not (pname and PLANET_BY_NAME[pname]) then return end
  local slot = get_or_adopt_engineer_slot(player.index, char, pname)
  if pname == "gleba" then
    local force = player.force
    if force and force.valid then
      storage.gleba_confirmation_done[force.name] = true
    end
  end
  spawn_linked_pod_on_surface(char.surface, player.force, char.position)
  if slot and player.character == char and not storage.initial_reveals_started[player.index] then
    local force = restore_player_force(player)
    if force and force.valid then
      storage.initial_reveals_started[player.index] = true
      start_landing_reveal(force, char.surface, char.position)
    end
  end
end

local function cleanup_player_storage(player_index)
  local anim = storage.landing_anims[player_index]
  if anim then
    cleanup_landing_rendering(anim)
    storage.landing_anims[player_index] = nil
  end

  local engineers = storage.player_engineers[player_index]
  if engineers then
    local slots = {}
    for slot_name in pairs(engineers) do
      table.insert(slots, slot_name)
    end
    for _, slot_name in ipairs(slots) do
      clear_engineer_slot(player_index, slot_name)
    end
  end
  storage.player_engineers[player_index] = nil

  local tags = storage.parked_tags[player_index]
  if tags then
    local slots = {}
    for slot_name in pairs(tags) do
      table.insert(slots, slot_name)
    end
    for _, slot_name in ipairs(slots) do
      remove_parked_tag(player_index, slot_name)
    end
    storage.parked_tags[player_index] = nil
  end

  storage.saved_roboport_enabled[player_index] = nil
  storage.stashed_defenses[player_index] = nil
  storage.gui_open[player_index] = nil
  storage.starting_loadouts[player_index] = nil
  storage.awaiting_initial_loadout[player_index] = nil
  storage.snapshot_due[player_index] = nil
  storage.respawn_origins[player_index] = nil
  storage.initial_reveals_started[player_index] = nil
end

local function close_gleba_confirmation(player)
  if not (player and player.valid) then return end
  local frame = player.gui.screen[GLEBA_CONFIRM_FRAME_NAME]
  if not (frame and frame.valid) then return end
  if player.opened == frame then player.opened = nil end
  if frame.valid then frame.destroy() end
end

local function show_gleba_confirmation(player)
  if not (player and player.valid) then return end
  local frame = player.gui.screen[GLEBA_CONFIRM_FRAME_NAME]
  if frame and frame.valid then
    player.opened = frame
    return
  end

  frame = player.gui.screen.add({
    type = "frame",
    name = GLEBA_CONFIRM_FRAME_NAME,
    caption = { "gui.me-gleba-confirm-title" },
    direction = "vertical"
  })
  frame.add({
    type = "label",
    caption = { "gui.me-gleba-confirm-message" }
  })
  local buttons = frame.add({ type = "flow", direction = "horizontal" })
  buttons.add({
    type = "button",
    name = GLEBA_CONFIRM_ACCEPT_NAME,
    caption = { "gui.me-gleba-confirm-accept" }
  })
  buttons.add({
    type = "button",
    name = GLEBA_CONFIRM_CANCEL_NAME,
    caption = { "gui.me-gleba-confirm-cancel" }
  })
  frame.force_auto_center()
  player.opened = frame
end

local function force_has_visited_gleba(force)
  if not (force and force.valid) then return false end
  for _, engineers in pairs(storage.player_engineers) do
    for slot_name, char in pairs(engineers) do
      if char and char.valid and char.force == force then
        local surf = char.surface
        if slot_name == "gleba" or (surf and surf.valid and surf.name == "gleba") then
          return true
        end
      end
    end
  end
  return false
end

-- ============================================================================
-- Core Switching Logic
-- ============================================================================
local function switch_to_planet(player, planet_name)
  ensure_storage()
  if not (player and player.valid) then return end
  if storage.landing_anims[player.index] then return end
  if not PLANET_BY_NAME[planet_name] then return end
  local force = restore_player_force(player)
  if not (force and force.valid) then return end

  if planet_name == "gleba" and not storage.gleba_confirmation_done[force.name] then
    local physical_surface = player.physical_surface
    local current_char = get_player_character(player)
    local viewing = (physical_surface and physical_surface.name)
      or (current_char and current_char.surface and current_char.surface.name)
      or nil
    if viewing == "gleba" or force_has_visited_gleba(force) then
      storage.gleba_confirmation_done[force.name] = true
    else
      show_gleba_confirmation(player)
      return
    end
  end

  -- Immediate-switch guard: capture starting loadout before leaving tick 2
  local current_char = find_physical_engineer(player)
  if storage.awaiting_initial_loadout[player.index] and current_char then
    register_initial_character(player, current_char)
    snapshot_loadout(player, current_char)
    storage.awaiting_initial_loadout[player.index] = nil
    storage.snapshot_due[player.index] = nil
  end

  local engineers = ptable(storage.player_engineers, player.index)

  -- Resolve the active engineer's immutable origin slot before touching anything.
  local current_slot = nil
  if current_char and current_char.valid then
    current_slot = find_engineer_slot(player.index, current_char)
    if not current_slot and player.controller_type ~= defines.controllers.cutscene then
      local surf = current_char.surface
      local surface_name = surf and surf.valid and surf.name or nil
      if surface_name and PLANET_BY_NAME[surface_name] then
        current_slot = get_or_adopt_engineer_slot(player.index, current_char, surface_name)
      end
    end
    if not current_slot then return end
  end

  local target_char = engineers[planet_name]

  -- Clicking the active engineer's own origin button:
  -- snap back if in Remote View, otherwise nothing to do.
  if target_char and target_char.valid and current_char and target_char == current_char then
    if player.controller_type ~= defines.controllers.character then
      attach_to_character(player, target_char)
      update_switcher_ui(player)
    end
    return
  end

  -- Reuse an existing engineer stored for this origin.
  if target_char and target_char.valid then
    if current_char and current_char.valid and current_slot then
      park_character(player, current_slot, current_char, force)
      if player.controller_type ~= defines.controllers.spectator then
        player.set_controller({ type = defines.controllers.spectator })
      end
    end
    unpark_character(player, planet_name, target_char, force)
    attach_to_character(player, target_char)
    update_switcher_ui(player)
    return
  end
  if target_char and not target_char.valid then
    engineers[planet_name] = nil
  end

  -- First landing for this origin: prepare surface/position before parking the
  -- current engineer so a failure cannot strand the player as a spectator.
  local surface = ensure_surface(planet_name, force)
  if not surface then return end
  local pos = find_spawn_position(surface)
  if not pos then return end

  local char = nil
  if CONFIG.LANDING_ANIMATION ~= "pod" then
    char = try_create_character(surface, pos, force)
    if not (char and char.valid) then
      log("Multi-Engineer: failed to create engineer on " .. planet_name .. "; keeping current engineer.")
      return
    end
  end

  start_landing_reveal(force, surface, pos)

  if current_char and current_char.valid and current_slot then
    park_character(player, current_slot, current_char, force)
    if player.controller_type ~= defines.controllers.spectator then
      player.set_controller({ type = defines.controllers.spectator })
    end
  end

  if CONFIG.LANDING_ANIMATION == "pod" then
    start_pod_landing(player, planet_name, surface, pos, force, current_char, current_slot)
    return
  end

  engineers[planet_name] = char
  apply_loadout(player, char)
  attach_to_character(player, char)
  spawn_linked_pod_on_surface(surface, force, pos)
  update_switcher_ui(player)
end

-- ============================================================================
-- Registration & Events
-- ============================================================================
local function register_player(player)
  ensure_storage()
  restore_player_force(player)
  build_toggle_button(player)
  local char = get_player_character(player)
  if char then
    register_initial_character(player, char)
  end
  if game.tick <= 60 then
    storage.awaiting_initial_loadout[player.index] = true
    storage.snapshot_due[player.index] = game.tick + 2
  end
end

script.on_init(function()
  ensure_storage()
  for _, player in pairs(game.players) do
    register_player(player)
  end
  normalize_linked_pods()
  ensure_all_required_technologies()
end)

local function prune_invalid_storage()
  for pi, by_planet in pairs(storage.player_engineers) do
    for planet_name, char in pairs(by_planet) do
      if not (char and char.valid) then
        by_planet[planet_name] = nil
      end
    end
    if not next(by_planet) then
      storage.player_engineers[pi] = nil
    end
  end

  for pi, tags in pairs(storage.parked_tags) do
    for planet_name, tag in pairs(tags) do
      if not (tag and tag.valid) then
        tags[planet_name] = nil
      end
    end
    if not next(tags) then
      storage.parked_tags[pi] = nil
    end
  end

  for pi, anim in pairs(storage.landing_anims) do
    local surface = game.surfaces[anim.planet_name]
    local player = game.get_player(pi)
    if not (player and player.valid and surface and surface.valid) then
      abort_landing_anim(pi, anim)
    end
  end

  for id, sweep in pairs(storage.landing_reveals) do
    local force = game.forces[sweep.force_name]
    local surface = game.surfaces[sweep.surface_name]
    if not (force and force.valid and surface and surface.valid)
      or not sweep.offsets or not sweep.center_chunk or not sweep.next_index then
      storage.landing_reveals[id] = nil
    end
  end

  for pi in pairs(storage.snapshot_due) do
    local player = game.get_player(pi)
    if not (player and player.valid) then
      storage.snapshot_due[pi] = nil
      storage.awaiting_initial_loadout[pi] = nil
    end
  end

  for pi in pairs(storage.respawn_origins) do
    local player = game.get_player(pi)
    if not (player and player.valid) then
      storage.respawn_origins[pi] = nil
    end
  end

  for key in pairs(storage.linked_pods_spawned) do
    local _, surface_name = key:match("^(.*):([^:]+)$")
    if surface_name then
      local surface = game.surfaces[surface_name]
      if not (surface and surface.valid) then
        storage.linked_pods_spawned[key] = nil
      end
    end
  end

  for key, pending in pairs(storage.linked_pods_pending) do
    local force = game.forces[pending.force_name]
    local surface = game.surfaces[pending.surface_name]
    if not (force and force.valid and surface and surface.valid)
      or storage.linked_pods_spawned[key] then
      storage.linked_pods_pending[key] = nil
    end
  end

  local player_indices = {}
  local function mark_indices(t)
    if t then
      for pi in pairs(t) do
        player_indices[pi] = true
      end
    end
  end
  mark_indices(storage.player_engineers)
  mark_indices(storage.parked_tags)
  mark_indices(storage.saved_roboport_enabled)
  mark_indices(storage.stashed_defenses)
  mark_indices(storage.gui_open)
  mark_indices(storage.starting_loadouts)
  mark_indices(storage.awaiting_initial_loadout)
  mark_indices(storage.snapshot_due)
  mark_indices(storage.respawn_origins)
  mark_indices(storage.landing_anims)
  mark_indices(storage.initial_reveals_started)
  for pi in pairs(player_indices) do
    local player = game.get_player(pi)
    if not (player and player.valid) then
      cleanup_player_storage(pi)
    end
  end
end

script.on_configuration_changed(function()
  ensure_storage()
  for _, player in pairs(game.players) do
    restore_player_force(player)
    normalize_engineer_slots(player.index)
    build_toggle_button(player)
    update_switcher_ui(player)
  end
  -- Restore required planet technologies before pruning invalidated engineer entries
  ensure_all_required_technologies()
  prune_invalid_storage()
  normalize_linked_pods()
end)

script.on_event(defines.events.on_pre_surface_deleted, function(event)
  ensure_storage()
  local surface = game.get_surface(event.surface_index)
  if not (surface and surface.valid) then return end
  local surface_name = surface.name

  for key in pairs(storage.linked_pods_spawned) do
    local _, sname = key:match("^(.*):([^:]+)$")
    if sname == surface_name then
      storage.linked_pods_spawned[key] = nil
    end
  end

  for key, pending in pairs(storage.linked_pods_pending) do
    if pending.surface_name == surface_name then
      storage.linked_pods_pending[key] = nil
    end
  end

  for pi, by_planet in pairs(storage.player_engineers) do
    local to_clear = {}
    for slot_name, char in pairs(by_planet) do
      if slot_name == surface_name or not (char and char.valid) then
        table.insert(to_clear, slot_name)
      else
        local cs = char.surface
        if cs and cs.valid and (cs.index == event.surface_index or cs.name == surface_name) then
          table.insert(to_clear, slot_name)
        end
      end
    end
    for _, slot_name in ipairs(to_clear) do
      clear_engineer_slot(pi, slot_name)
    end
  end

  for pi, by_slot in pairs(storage.saved_roboport_enabled) do
    if by_slot[surface_name] then
      by_slot[surface_name] = nil
      if not next(by_slot) then storage.saved_roboport_enabled[pi] = nil end
    end
  end

  for pi, by_slot in pairs(storage.stashed_defenses) do
    if by_slot[surface_name] then
      by_slot[surface_name] = nil
      if not next(by_slot) then storage.stashed_defenses[pi] = nil end
    end
  end

  for pi, tags in pairs(storage.parked_tags) do
    local to_remove = {}
    for slot_name, tag in pairs(tags) do
      if slot_name == surface_name or not (tag and tag.valid) then
        table.insert(to_remove, slot_name)
      else
        local ts = tag.surface
        if ts and ts.valid and (ts.index == event.surface_index or ts.name == surface_name) then
          table.insert(to_remove, slot_name)
        end
      end
    end
    for _, slot_name in ipairs(to_remove) do
      remove_parked_tag(pi, slot_name)
    end
    if not next(tags) then storage.parked_tags[pi] = nil end
  end

  for pi, anim in pairs(storage.landing_anims) do
    if anim.planet_name == surface_name then
      abort_landing_anim(pi, anim)
    end
  end

  for id, sweep in pairs(storage.landing_reveals) do
    if sweep.surface_name == surface_name then
      storage.landing_reveals[id] = nil
    end
  end
end)

script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player and player.valid then register_player(player) end
end)

-- Manual travel: keep tracked engineers locked to their origin; only adopt an
-- untracked character when its origin slot is free.
script.on_event(defines.events.on_player_changed_surface, function(event)
  ensure_storage()
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  local force = restore_player_force(player)
  local char = player.character
  local surf = player.physical_surface
  if char and char.valid and surf and PLANET_BY_NAME[surf.name] then
    get_or_adopt_engineer_slot(player.index, char, surf.name)
    spawn_linked_pod_on_surface(surf, force, char.position)
    if surf.name == "gleba" and force and force.valid then
      storage.gleba_confirmation_done[force.name] = true
    end
    unlock_planet_discovery(force, surf.name)
  end
  update_switcher_ui(player)
end)

script.on_event(defines.events.on_player_joined_game, function(event)
  ensure_storage()
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  local force = restore_player_force(player)
  normalize_engineer_slots(player.index)
  build_toggle_button(player)
  local char = get_player_character(player)
  if char then
    register_initial_character(player, char)
  end
  if force and force.valid then
    ensure_force_technologies(force)
  end
  update_switcher_ui(player)
end)

script.on_event(defines.events.on_player_respawned, function(event)
  ensure_storage()
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  restore_player_force(player)
  local char = player.character
  local surf = player.physical_surface
  if char and char.valid and surf then
    local origin = storage.respawn_origins[player.index]
    storage.respawn_origins[player.index] = nil
    local slot = nil
    if origin and PLANET_BY_NAME[origin] then
      slot = get_or_adopt_engineer_slot(player.index, char, origin)
    end
    if not slot and PLANET_BY_NAME[surf.name] then
      slot = get_or_adopt_engineer_slot(player.index, char, surf.name)
    end
    if not slot then
      for _, p in ipairs(PLANETS) do
        slot = get_or_adopt_engineer_slot(player.index, char, p.name)
        if slot then break end
      end
    end
    if PLANET_BY_NAME[surf.name] then
      unlock_planet_discovery(player.force, surf.name)
    end
  end
  update_switcher_ui(player)
end)

script.on_event(defines.events.on_player_removed, function(event)
  ensure_storage()
  cleanup_player_storage(event.player_index)
end)

script.on_event(defines.events.on_technology_effects_reset, function(event)
  ensure_storage()
  if event.force and event.force.valid then
    ensure_force_technologies(event.force)
  end
end)

script.on_event(defines.events.on_research_reversed, function(event)
  ensure_storage()
  local tech = event.research
  if tech and tech.valid and tech.force and tech.force.valid then
    ensure_force_technologies(tech.force)
  end
end)

-- Keep placed Linked Crashed Pods bound to the force's link_id and indestructible
local function on_pod_built(event)
  local ent = event.entity
  if ent and ent.valid and ent.name == "me-linked-crashed-pod" then
    ensure_storage()
    configure_linked_pod(ent)
    local force = ent.force
    local surface = ent.surface
    if force and force.valid and surface and surface.valid then
      local key = force.name .. ":" .. surface.name
      storage.linked_pods_spawned[key] = true
      storage.linked_pods_pending[key] = nil
    end
  end
end
script.on_event(defines.events.on_built_entity, on_pod_built)
script.on_event(defines.events.on_robot_built_entity, on_pod_built)
script.on_event(defines.events.on_space_platform_built_entity, on_pod_built)
script.on_event(defines.events.script_raised_built, on_pod_built)

-- GUI clicks
script.on_event(defines.events.on_gui_click, function(event)
  ensure_storage()
  local elem = event.element
  if not (elem and elem.valid) then return end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end

  if elem.name == GLEBA_CONFIRM_ACCEPT_NAME then
    close_gleba_confirmation(player)
    local force = restore_player_force(player)
    if force and force.valid then
      storage.gleba_confirmation_done[force.name] = true
      switch_to_planet(player, "gleba")
    end
  elseif elem.name == GLEBA_CONFIRM_CANCEL_NAME then
    close_gleba_confirmation(player)
  elseif elem.name == UI_BUTTON_NAME then
    storage.gui_open[player.index] = not storage.gui_open[player.index]
    update_switcher_ui(player)
  elseif elem.name:sub(1, #UI_PLANET_BTN_PREFIX) == UI_PLANET_BTN_PREFIX then
    local planet_name = elem.name:sub(#UI_PLANET_BTN_PREFIX + 1)
    switch_to_planet(player, planet_name)
  end
end)

script.on_event(defines.events.on_gui_closed, function(event)
  local player = game.get_player(event.player_index)
  local elem = event.element
  if player and player.valid and elem and elem.valid and elem.name == GLEBA_CONFIRM_FRAME_NAME then
    close_gleba_confirmation(player)
  end
end)

-- Hotkey
script.on_event("me-toggle-switcher", function(event)
  ensure_storage()
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  storage.gui_open[player.index] = not storage.gui_open[player.index]
  update_switcher_ui(player)
end)

-- Cutscene skip/cancel safety
script.on_event(defines.events.on_cutscene_cancelled, function(event)
  ensure_storage()
  local anim = storage.landing_anims[event.player_index]
  if anim then
    finish_landing_anim(event.player_index, anim)
  elseif storage.awaiting_initial_loadout[event.player_index] then
    -- Give starter-gear mods that trigger on cutscene exit a couple ticks to finish equipping
    storage.snapshot_due[event.player_index] = game.tick + 2
  end
end)

-- Tick handler: starting loadout snapshot & drop-pod animation
script.on_event(defines.events.on_tick, function(event)
  local has_snapshots = storage.snapshot_due and next(storage.snapshot_due) ~= nil
  local has_landings = storage.landing_anims and next(storage.landing_anims) ~= nil
  local has_reveals = storage.landing_reveals and next(storage.landing_reveals) ~= nil
  if not (has_snapshots or has_landings or has_reveals) then return end

  -- 1. Deferred initial loadout snapshot
  if storage.snapshot_due then
    for pi, due in pairs(storage.snapshot_due) do
      if event.tick >= due then
        local player = game.get_player(pi)
        if not (player and player.valid) then
          storage.snapshot_due[pi] = nil
          storage.awaiting_initial_loadout[pi] = nil
        elseif player.character and player.character.valid then
          -- Wait until the intro cutscene ends so starter-gear mods (e.g. MyQuickStart) have run
          register_initial_character(player, player.character)
          snapshot_loadout(player, player.character)
          storage.snapshot_due[pi] = nil
          storage.awaiting_initial_loadout[pi] = nil
        else
          -- Still in intro cutscene (or waiting for character): register Nauvis/pod now, keep waiting to snapshot
          local cutscene_char = player.cutscene_character
          if cutscene_char and cutscene_char.valid then
            register_initial_character(player, cutscene_char)
          end
          storage.snapshot_due[pi] = event.tick + 10
        end
      end
    end
  end

  -- 2. Drop-pod landing animations
  if storage.landing_anims then
    for pi, anim in pairs(storage.landing_anims) do
      local elapsed = event.tick - anim.start_tick
      local surface = game.surfaces[anim.planet_name]
      if surface and surface.valid then
        if elapsed < CONFIG.IMPACT_TICK then
          local t = elapsed / CONFIG.IMPACT_TICK
          local ease = t * t
          local h = (1 - ease) * 45
          local pod_pos = { x = anim.pos.x, y = anim.pos.y - h }
          if anim.pod_obj and anim.pod_obj.valid then
            anim.pod_obj.target = pod_pos
          end
          if anim.shadow_obj and anim.shadow_obj.valid then
            anim.shadow_obj.target = { x = anim.pos.x + h * 0.45, y = anim.pos.y + h * 0.1 }
            local s = 0.4 + 0.6 * ease
            anim.shadow_obj.x_scale = s
            anim.shadow_obj.y_scale = s
          end
          surface.create_trivial_smoke({ name = "smoke", position = { pod_pos.x, pod_pos.y + 0.8 } })
        elseif not anim.impacted then
          anim.impacted = true
          if anim.pod_obj and anim.pod_obj.valid then
            anim.pod_obj.target = anim.pos
            anim.pod_obj.render_layer = "object"
          end
          if anim.shadow_obj and anim.shadow_obj.valid then
            anim.shadow_obj.target = anim.pos
            anim.shadow_obj.x_scale = 1
            anim.shadow_obj.y_scale = 1
          end
          surface.create_entity({ name = "big-explosion", position = anim.pos })
          local rng = game.create_random_generator()
          for _ = 1, 8 do
            surface.create_trivial_smoke({
              name = "smoke",
              position = { anim.pos.x + (rng() - 0.5) * 4, anim.pos.y + (rng() - 0.5) * 4 }
            })
          end
        end
      end
      if elapsed >= CONFIG.END_TICK then
        finish_landing_anim(pi, anim)
      end
    end
  end

  -- 3. Expanding landing reveal sweep
  if storage.landing_reveals then
    for id, sweep in pairs(storage.landing_reveals) do
      if event.tick >= sweep.next_tick then
        advance_landing_reveal(id, sweep)
      end
    end
  end
end)

-- In-place live evolution tooltips every 60 ticks
script.on_nth_tick(60, function()
  if not (storage.gui_open and next(storage.gui_open)) then return end
  for pi, is_open in pairs(storage.gui_open) do
    if is_open then
      local player = game.get_player(pi)
      if player and player.valid then
        update_switcher_ui(player)
      end
    end
  end
end)

-- Retry linked-pod placement that initially failed
script.on_nth_tick(300, retry_pending_linked_pods)

-- Cleanup on character death
script.on_event(defines.events.on_entity_died, function(event)
  ensure_storage()
  local ent = event.entity
  if not (ent and ent.valid and ent.type == "character") then return end
  for pi, by_planet in pairs(storage.player_engineers) do
    for planet_name, char in pairs(by_planet) do
      if char == ent then
        storage.respawn_origins[pi] = planet_name
        local stashed = storage.stashed_defenses[pi] and storage.stashed_defenses[pi][planet_name]
        if stashed then
          for _, eq in ipairs(stashed) do
            if ent.surface and ent.surface.valid then
              ent.surface.spill_item_stack({
                position = ent.position,
                stack = { name = eq.name, count = 1, quality = eq.quality },
                enable_looted = true,
                force = ent.force
              })
            end
          end
        end
        clear_engineer_slot(pi, planet_name)
      end
    end
  end
end, { { filter = "type", type = "character" } })

-- Chat command: manual loadout snapshot
commands.add_command("me-snapshot-loadout", { "command-help.me-snapshot-loadout" }, function(cmd)
  ensure_storage()
  if not cmd.player_index then return end
  local player = game.get_player(cmd.player_index)
  if not (player and player.valid and player.character and player.character.valid) then return end
  snapshot_loadout(player, player.character)
end)