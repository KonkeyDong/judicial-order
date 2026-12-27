package ai_roles

import "core:log"

import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

aggressive_melee_take_turn :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	attacker := game_pkg.game_current_unit(game)
	if attacker == nil || !attacker.on_map {
		return
	}

	source := game_pkg.Grid_Coord {
		x = attacker.grid_x,
		y = attacker.grid_y,
	}
	weapon := unit_pkg.equipped_weapon_data(attacker).distance_range
	stops := aggressive_melee_stops(game, attacker, source)

	plan := &game.contexts.ai_plan
	plan.source = source
	plan.destination = source
	plan.target = game_pkg.AI_PLAN_COORD_INVALID
	plan.action = .Stay

	choice, found := aggressive_melee_best_target(game, attacker, stops[:], source, weapon)
	if found {
		plan.action = .Attack
		plan.destination = choice.stance
		plan.target = game_pkg.Grid_Coord {
			x = choice.defender.grid_x,
			y = choice.defender.grid_y,
		}
		return
	}

	plan.destination = aggressive_melee_closer_tile(game, attacker, stops[:], source)
}

Melee_Choice :: struct {
	defender: ^unit_pkg.Unit,
	stance:   game_pkg.Grid_Coord,
	damage:   int,
	kill:     bool,
}

@(private = "file")
aggressive_melee_best_target :: proc(
	game: ^game_pkg.Game,
	attacker: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	weapon: defs.Tile_Range,
) -> (
	choice: Melee_Choice,
	found: bool,
) {
	for defender in game.units {
		if !aggressive_melee_is_foe(attacker, defender) {
			continue
		}

		stance, stance_ok := aggressive_melee_stance(stops, source, defender, weapon)
		if !stance_ok {
			continue
		}

		damage, sure_hit := unit_pkg.combat_preview_attack_damage(attacker, defender)
		next := Melee_Choice {
			defender = defender,
			stance   = stance,
			damage   = damage,
			kill     = sure_hit && damage >= defender.hp.current,
		}
		if !found || aggressive_melee_better(next, choice) {
			choice = next
			found = true
		}
	}

	return
}

@(private = "file")
aggressive_melee_better :: proc(next, best: Melee_Choice) -> bool {
	if next.kill != best.kill {
		return next.kill
	}

	if next.defender.main_character != best.defender.main_character {
		return next.defender.main_character
	}

	return next.damage > best.damage
}

@(private = "file")
aggressive_melee_stance :: proc(
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	defender: ^unit_pkg.Unit,
	weapon: defs.Tile_Range,
) -> (
	chosen: game_pkg.Grid_Coord,
	ok: bool,
) {
	chosen_dist := 0
	for stop in stops {
		dist := aggressive_melee_manhattan(stop.x, stop.y, defender.grid_x, defender.grid_y)
		if dist < int(weapon.min) || dist > int(weapon.max) {
			continue
		}

		if !ok {
			chosen = stop
			chosen_dist = dist
			ok = true
			continue
		}

		if chosen == source {
			continue
		}

		if stop == source ||
		   dist < chosen_dist ||
		   (dist == chosen_dist && aggressive_melee_coord_before(stop, chosen)) {
			chosen = stop
			chosen_dist = dist
		}
	}

	return
}

@(private = "file")
aggressive_melee_closer_tile :: proc(
	game: ^game_pkg.Game,
	attacker: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
) -> game_pkg.Grid_Coord {
	nearest, nearest_ok := aggressive_melee_nearest_foe(game, attacker, source)
	if !nearest_ok || len(stops) == 0 {
		return source
	}

	best := source
	best_dist := aggressive_melee_manhattan(source.x, source.y, nearest.grid_x, nearest.grid_y)
	best_set := false
	for stop in stops {
		dist := aggressive_melee_manhattan(stop.x, stop.y, nearest.grid_x, nearest.grid_y)
		if !best_set || dist < best_dist || (dist == best_dist && stop == source) {
			best = stop
			best_dist = dist
			best_set = true
			continue
		}

		if dist == best_dist && best != source && aggressive_melee_coord_before(stop, best) {
			best = stop
		}
	}

	return best
}

@(private = "file")
aggressive_melee_nearest_foe :: proc(
	game: ^game_pkg.Game,
	attacker: ^unit_pkg.Unit,
	source: game_pkg.Grid_Coord,
) -> (
	nearest: ^unit_pkg.Unit,
	ok: bool,
) {
	nearest_dist := 0
	for defender in game.units {
		if !aggressive_melee_is_foe(attacker, defender) {
			continue
		}

		dist := aggressive_melee_manhattan(source.x, source.y, defender.grid_x, defender.grid_y)
		if !ok ||
		   dist < nearest_dist ||
		   (dist == nearest_dist &&
				   aggressive_melee_coord_before(
					   game_pkg.Grid_Coord{x = defender.grid_x, y = defender.grid_y},
					   game_pkg.Grid_Coord{x = nearest.grid_x, y = nearest.grid_y},
				   )) {
			nearest = defender
			nearest_dist = dist
			ok = true
		}
	}

	return
}

@(private = "file")
aggressive_melee_stops :: proc(
	game: ^game_pkg.Game,
	attacker: ^unit_pkg.Unit,
	source: game_pkg.Grid_Coord,
) -> [dynamic]game_pkg.Grid_Coord {
	game_pkg.grid_calculate_unit_movement_range(&game.grid, attacker)
	stops := make([dynamic]game_pkg.Grid_Coord, context.temp_allocator)
	for coord in game.grid.range_coords {
		if aggressive_melee_can_stop(game, coord, source) {
			append(&stops, coord)
		}
	}

	if len(stops) == 0 {
		append(&stops, source)
	}

	return stops
}

@(private = "file")
aggressive_melee_can_stop :: proc(
	game: ^game_pkg.Game,
	coord, source: game_pkg.Grid_Coord,
) -> bool {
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
aggressive_melee_is_foe :: proc(attacker, other: ^unit_pkg.Unit) -> bool {
	if other == nil || other == attacker {
		return false
	}

	if !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly != attacker.friendly
}

@(private = "file")
aggressive_melee_manhattan :: proc(ax, ay, bx, by: int) -> int {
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
aggressive_melee_coord_before :: proc(a, b: game_pkg.Grid_Coord) -> bool {
	if a.y != b.y {
		return a.y < b.y
	}

	return a.x < b.x
}
