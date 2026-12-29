package ai_roles

import "core:log"

import "../catalog"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

aggressive_magic_take_turn :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	caster := game_pkg.game_current_unit(game)
	if caster == nil || !caster.on_map {
		return
	}

	source := game_pkg.Grid_Coord {
		x = caster.grid_x,
		y = caster.grid_y,
	}
	stops := magic_stops(game, caster, source)

	plan := &game.contexts.ai_plan
	plan.source = source
	plan.destination = source
	plan.target = game_pkg.AI_PLAN_COORD_INVALID
	plan.action = .Stay
	plan.spell = .NoSpell
	plan.item_slot = -1

	choice, found := magic_best_cast(game, caster, stops[:], source)
	if found {
		plan.action = .Magic
		plan.spell = choice.spell
		plan.item_slot = choice.item_slot
		plan.destination = choice.stance
		plan.target = choice.center
		return
	}

	plan.destination = magic_retreat(game, caster, stops[:], source)
}

Magic_Choice :: struct {
	spell:     defs.Magic_Name,
	item_slot: int,
	mp_cost:   int,
	stance:    game_pkg.Grid_Coord,
	center:    game_pkg.Grid_Coord,
	kills:     int,
	damage:    int,
	hits:      int,
	lead:      bool,
	safe:      bool,
	screened:  bool,
	open:      bool,
}

@(private = "file")
magic_best_cast :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
) -> (
	best: Magic_Choice,
	found: bool,
) {
	for bucket in 0 ..< defs.MAX_BUCKET_SIZE {
		count := caster.known_spell_counts[bucket]
		for i in 0 ..< count {
			name := caster.known_spells[bucket][i]
			data := catalog.magic_get(name)
			if !magic_known_attack(caster, data) {
				continue
			}

			best, found = magic_offer_spell(
				game,
				caster,
				stops,
				source,
				data,
				-1,
				data.mp_cost,
				best,
				found,
			)
		}
	}

	for slot in 0 ..< defs.MAX_BUCKET_SIZE {
		held := caster.items[slot]
		if unit_pkg.item_slot_is_empty(held) || held.damaged {
			continue
		}

		if !unit_pkg.item_is_usable(held.name, caster.job) {
			continue
		}

		item := catalog.item_get(held.name)
		data := catalog.magic_get(item.spell_name)
		if data.effect_type != .Damage {
			continue
		}

		best, found = magic_offer_spell(game, caster, stops, source, data, slot, 0, best, found)
	}

	return
}

@(private = "file")
magic_known_attack :: proc(caster: ^unit_pkg.Unit, data: catalog.Magic_Data) -> bool {
	if data.name == .NoSpell || caster.mp.current < data.mp_cost {
		return false
	}

	if data.effect_type == .Damage || data.effect_type == .Desoul {
		return true
	}

	return data.magic_type == .Fire || data.magic_type == .Ice || data.magic_type == .Lightning
}

@(private = "file")
magic_offer_spell :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	data: catalog.Magic_Data,
	item_slot: int,
	mp_cost: int,
	best: Magic_Choice,
	found: bool,
) -> (
	choice: Magic_Choice,
	ok: bool,
) {
	choice = best
	ok = found
	for center in game.units {
		if !magic_is_foe(caster, center) {
			continue
		}

		center_at := game_pkg.Grid_Coord {
			x = center.grid_x,
			y = center.grid_y,
		}
		stance, stance_ok := magic_stance(
			game,
			caster,
			stops,
			source,
			center_at,
			data.distance_range,
		)
		if !stance_ok {
			continue
		}

		kills, damage, hits := magic_blast(game, caster, center_at, data)
		if hits == 0 {
			continue
		}

		// An area spell stays when another enemy is caught, or when this cast kills the one it catches.
		if int(data.target_range.max) > 0 && hits < 2 && kills < 1 {
			continue
		}

		next := Magic_Choice {
			spell     = data.name,
			item_slot = item_slot,
			mp_cost   = mp_cost,
			stance    = stance.at,
			center    = center_at,
			kills     = kills,
			damage    = damage,
			hits      = hits,
			lead      = center.main_character,
			safe      = stance.safe,
			screened  = stance.screened,
			open      = stance.open,
		}
		if !ok || magic_choice_better(next, choice, source) {
			choice = next
			ok = true
		}
	}

	return
}

@(private = "file")
magic_blast :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	center: game_pkg.Grid_Coord,
	data: catalog.Magic_Data,
) -> (
	kills: int,
	damage: int,
	hits: int,
) {
	for foe in game.units {
		if !magic_is_foe(caster, foe) || unit_pkg.has_status(foe, .Shield) {
			continue
		}

		dist := magic_manhattan(center.x, center.y, foe.grid_x, foe.grid_y)
		if dist < int(data.target_range.min) || dist > int(data.target_range.max) {
			continue
		}

		hits += 1
		if data.effect_type == .Desoul {
			kills += 1
			continue
		}

		dealt := data.effect_value
		if dealt > foe.hp.current {
			dealt = foe.hp.current
		}

		damage += dealt
		if data.effect_value >= foe.hp.current {
			kills += 1
		}
	}

	return
}

@(private = "file")
// More kills, then the blast's capped damage, then more enemies in that blast, then lower MP.
magic_choice_better :: proc(next, best: Magic_Choice, source: game_pkg.Grid_Coord) -> bool {
	if next.kills != best.kills {
		return next.kills > best.kills
	}

	if next.damage != best.damage {
		return next.damage > best.damage
	}

	if next.hits != best.hits {
		return next.hits > best.hits
	}

	if next.mp_cost != best.mp_cost {
		return next.mp_cost < best.mp_cost
	}

	if next.lead != best.lead {
		return next.lead
	}

	if next.safe != best.safe {
		return next.safe
	}

	if next.screened != best.screened {
		return next.screened
	}

	if next.open != best.open {
		return next.open
	}

	next_here := next.stance == source
	best_here := best.stance == source
	if next_here != best_here {
		return next_here
	}

	if next.center != best.center {
		return magic_coord_before(next.center, best.center)
	}

	return magic_coord_before(next.stance, best.stance)
}

Magic_Place :: struct {
	at:       game_pkg.Grid_Coord,
	safe:     bool,
	dist:     int,
	screened: bool,
	open:     bool,
}

@(private = "file")
magic_stance :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source, center: game_pkg.Grid_Coord,
	reach: defs.Tile_Range,
) -> (
	chosen: Magic_Place,
	ok: bool,
) {
	for stop in stops {
		dist := magic_manhattan(stop.x, stop.y, center.x, center.y)
		if dist < int(reach.min) || dist > int(reach.max) {
			continue
		}

		place := magic_place(game, caster, stop, source, center, dist)
		if !ok ||
		   magic_place_better(
			   place.at,
			   chosen.at,
			   source,
			   place.safe,
			   chosen.safe,
			   place.dist,
			   chosen.dist,
			   place.screened,
			   chosen.screened,
			   place.open,
			   chosen.open,
			   center,
			   center,
		   ) {
			chosen = place
			ok = true
		}
	}

	return
}

@(private = "file")
magic_place :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stop, source, center: game_pkg.Grid_Coord,
	dist: int,
) -> Magic_Place {
	return Magic_Place {
		at = stop,
		safe = magic_stop_safe(game, caster, stop),
		dist = dist,
		screened = magic_screened(game, caster, stop, center),
		open = magic_stop_open(game, stop, source),
	}
}

// safe, then farther from the threat, then a friendly already between, then an empty tile.
@(private = "file")
magic_place_better :: proc(
	next_at, best_at, source: game_pkg.Grid_Coord,
	next_safe, best_safe: bool,
	next_dist, best_dist: int,
	next_screened, best_screened: bool,
	next_open, best_open: bool,
	next_center, best_center: game_pkg.Grid_Coord,
) -> bool {
	if next_safe != best_safe {
		return next_safe
	}

	if next_dist != best_dist {
		return next_dist > best_dist
	}

	if next_screened != best_screened {
		return next_screened
	}

	if next_open != best_open {
		return next_open
	}

	next_here := next_at == source
	best_here := best_at == source
	if next_here != best_here {
		return next_here
	}

	if next_center != best_center {
		return magic_coord_before(next_center, best_center)
	}

	return magic_coord_before(next_at, best_at)
}

@(private = "file")
magic_retreat :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
) -> game_pkg.Grid_Coord {
	nearest, nearest_ok := magic_nearest_foe(game, caster)
	if !nearest_ok || len(stops) == 0 {
		return source
	}

	threat := game_pkg.Grid_Coord {
		x = nearest.grid_x,
		y = nearest.grid_y,
	}
	chosen := source
	chosen_place := magic_place(
		game,
		caster,
		source,
		source,
		threat,
		magic_manhattan(source.x, source.y, threat.x, threat.y),
	)
	chosen_set := false
	for stop in stops {
		dist := magic_manhattan(stop.x, stop.y, threat.x, threat.y)
		place := magic_place(game, caster, stop, source, threat, dist)
		if !chosen_set ||
		   magic_place_better(
			   place.at,
			   chosen_place.at,
			   source,
			   place.safe,
			   chosen_place.safe,
			   place.dist,
			   chosen_place.dist,
			   place.screened,
			   chosen_place.screened,
			   place.open,
			   chosen_place.open,
			   threat,
			   threat,
		   ) {
			chosen = stop
			chosen_place = place
			chosen_set = true
		}
	}

	return chosen
}

@(private = "file")
magic_nearest_foe :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
) -> (
	nearest: ^unit_pkg.Unit,
	ok: bool,
) {
	nearest_dist := 0
	for foe in game.units {
		if !magic_is_foe(caster, foe) {
			continue
		}

		dist := magic_manhattan(caster.grid_x, caster.grid_y, foe.grid_x, foe.grid_y)
		foe_at := game_pkg.Grid_Coord {
			x = foe.grid_x,
			y = foe.grid_y,
		}
		nearest_at := game_pkg.Grid_Coord {
			x = 0,
			y = 0,
		}
		if ok {
			nearest_at = {
				x = nearest.grid_x,
				y = nearest.grid_y,
			}
		}

		if !ok ||
		   dist < nearest_dist ||
		   (dist == nearest_dist && magic_coord_before(foe_at, nearest_at)) {
			nearest = foe
			nearest_dist = dist
			ok = true
		}
	}

	return
}

@(private = "file")
magic_stop_safe :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stop: game_pkg.Grid_Coord,
) -> bool {
	for foe in game.units {
		if !magic_is_foe(caster, foe) {
			continue
		}

		dist := magic_manhattan(stop.x, stop.y, foe.grid_x, foe.grid_y)
		reach := unit_pkg.equipped_weapon_data(foe).distance_range
		if dist >= int(reach.min) && dist <= int(reach.max) {
			return false
		}
	}

	return true
}

@(private = "file")
magic_screened :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stop, center: game_pkg.Grid_Coord,
) -> bool {
	span := magic_manhattan(stop.x, stop.y, center.x, center.y)
	for friend in game.units {
		if !magic_is_other_friendly(caster, friend) {
			continue
		}

		to_friend := magic_manhattan(stop.x, stop.y, friend.grid_x, friend.grid_y)
		to_center := magic_manhattan(friend.grid_x, friend.grid_y, center.x, center.y)
		if to_friend > 0 && to_center > 0 && to_friend + to_center == span {
			return true
		}
	}

	return false
}

@(private = "file")
magic_stop_open :: proc(game: ^game_pkg.Game, stop, source: game_pkg.Grid_Coord) -> bool {
	if stop == source {
		return true
	}

	block := game_pkg.grid_block_at(&game.grid, stop.x, stop.y)
	if block == nil {
		return false
	}

	return block.occupant == nil && block.visitor == nil
}

@(private = "file")
magic_stops :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	source: game_pkg.Grid_Coord,
) -> [dynamic]game_pkg.Grid_Coord {
	game_pkg.grid_calculate_unit_movement_range(&game.grid, caster)
	stops := make([dynamic]game_pkg.Grid_Coord, context.temp_allocator)
	for coord in game.grid.range_coords {
		if magic_can_stop(game, coord, source) {
			append(&stops, coord)
		}
	}

	if len(stops) == 0 {
		append(&stops, source)
	}

	return stops
}

@(private = "file")
magic_can_stop :: proc(game: ^game_pkg.Game, coord, source: game_pkg.Grid_Coord) -> bool {
	if coord == source {
		return true
	}

	block := game_pkg.grid_block_at(&game.grid, coord.x, coord.y)
	if block == nil {
		return false
	}

	return !game_pkg.block_is_fully_occupied(block)
}

@(private = "file")
magic_is_foe :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || other == caster {
		return false
	}

	if !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly != caster.friendly
}

@(private = "file")
magic_is_other_friendly :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || other == caster {
		return false
	}

	if !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly == caster.friendly
}

@(private = "file")
magic_manhattan :: proc(ax, ay, bx, by: int) -> int {
	dx := ax - bx
	dy := ay - by
	if dx < 0 {
		dx = -dx
	}

	if dy < 0 {
		dy = -dy
	}

	return dx + dy
}

@(private = "file")
magic_coord_before :: proc(a, b: game_pkg.Grid_Coord) -> bool {
	if a.y != b.y {
		return a.y < b.y
	}

	return a.x < b.x
}
