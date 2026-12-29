package ai_roles

import "core:log"

import "../catalog"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

// Skip a heal when current HP is above this percent of max.
SUPPORT_HEALER_HP_PERCENT :: 75

support_healer_take_turn :: proc(game: ^game_pkg.Game) {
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
	stops := healer_stops(game, caster, source)
	line := healer_front_line(game, caster)

	plan := &game.contexts.ai_plan
	plan.source = source
	plan.destination = source
	plan.target = game_pkg.AI_PLAN_COORD_INVALID
	plan.action = .Stay
	plan.spell = .NoSpell
	plan.item_slot = -1

	patients := make([dynamic]^unit_pkg.Unit, context.temp_allocator)
	for unit in game.units {
		if healer_is_patient(caster, unit) {
			healer_insert_patient(&patients, unit)
		}
	}

	for patient in patients {
		choice, found := healer_best_choice(caster, patient, stops[:], source, line)
		if !found {
			continue
		}

		plan.action = choice.action
		plan.destination = choice.stance
		plan.target = game_pkg.Grid_Coord {
			x = patient.grid_x,
			y = patient.grid_y,
		}
		plan.spell = choice.spell
		plan.item_slot = choice.item_slot
		return
	}

	// A cure runs when nobody is at or under the heal percent.
	if len(patients) == 0 {
		afflicted := make([dynamic]^unit_pkg.Unit, context.temp_allocator)
		for unit in game.units {
			if healer_is_friendly(caster, unit) && healer_has_debuff(unit) {
				healer_insert_afflicted(&afflicted, unit)
			}
		}

		for patient in afflicted {
			choice, found := healer_best_cure(caster, patient, stops[:], source, line)
			if !found {
				continue
			}

			plan.action = choice.action
			plan.destination = choice.stance
			plan.target = game_pkg.Grid_Coord {
				x = patient.grid_x,
				y = patient.grid_y,
			}
			plan.spell = choice.spell
			plan.item_slot = choice.item_slot
			return
		}
	}

	plan.destination = healer_patrol(game, caster, stops[:], source, line)
}

Healer_Line :: struct {
	has:        bool,
	threat:     game_pkg.Grid_Coord,
	front_dist: int,
}

Healer_Choice :: struct {
	action:    defs.AI_Action,
	spell:     defs.Magic_Name,
	item_slot: int,
	effect:    int,
	mp_cost:   int,
	stance:    game_pkg.Grid_Coord,
	covers:    bool,
}

@(private = "file")
healer_is_patient :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	if other.friendly != caster.friendly {
		return false
	}

	if other.hp.max <= 0 {
		return false
	}

	return other.hp.current * 100 <= other.hp.max * SUPPORT_HEALER_HP_PERCENT
}

@(private = "file")
healer_patient_before :: proc(a, b: ^unit_pkg.Unit) -> bool {
	if a.hp.current != b.hp.current {
		return a.hp.current < b.hp.current
	}

	if a.defense != b.defense {
		return a.defense < b.defense
	}

	missing_a := a.hp.max - a.hp.current
	missing_b := b.hp.max - b.hp.current
	if missing_a != missing_b {
		return missing_a > missing_b
	}

	return healer_coord_before(
		game_pkg.Grid_Coord{x = a.grid_x, y = a.grid_y},
		game_pkg.Grid_Coord{x = b.grid_x, y = b.grid_y},
	)
}

@(private = "file")
healer_insert_patient :: proc(patients: ^[dynamic]^unit_pkg.Unit, unit: ^unit_pkg.Unit) {
	for i in 0 ..< len(patients) {
		if healer_patient_before(unit, patients[i]) {
			inject_at(patients, i, unit)
			return
		}
	}

	append(patients, unit)
}

@(private = "file")
healer_best_choice :: proc(
	caster, patient: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	line: Healer_Line,
) -> (
	best: Healer_Choice,
	found: bool,
) {
	patient_at := game_pkg.Grid_Coord {
		x = patient.grid_x,
		y = patient.grid_y,
	}
	missing := patient.hp.max - patient.hp.current
	if missing < 0 {
		missing = 0
	}

	for bucket in 0 ..< defs.MAX_BUCKET_SIZE {
		count := caster.known_spell_counts[bucket]
		for i in 0 ..< count {
			name := caster.known_spells[bucket][i]
			data := catalog.magic_get(name)
			if data.effect_type != .Heal || caster.mp.current < data.mp_cost {
				continue
			}

			best, found = healer_offer(
				best,
				found,
				source,
				healer_offer_fields(
					.Heal,
					name,
					-1,
					data.effect_value,
					data.mp_cost,
					stops,
					source,
					patient_at,
					data.distance_range,
					line,
					missing,
				),
			)
		}
	}

	for slot in 0 ..< defs.MAX_BUCKET_SIZE {
		held := caster.items[slot]
		if unit_pkg.item_slot_is_empty(held) {
			continue
		}

		data := catalog.item_get(held.name)
		if data.type != .Consumable {
			continue
		}

		if data.effect_type != .Heal && data.effect_type != .HealAllFull {
			continue
		}

		best, found = healer_offer(
			best,
			found,
			source,
			healer_offer_fields(
				.Use_Item,
				.NoSpell,
				slot,
				data.effect_value,
				0,
				stops,
				source,
				patient_at,
				data.distance_range,
				line,
				missing,
			),
		)
	}

	return
}

@(private = "file")
healer_best_cure :: proc(
	caster, patient: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	line: Healer_Line,
) -> (
	best: Healer_Choice,
	found: bool,
) {
	patient_at := game_pkg.Grid_Coord {
		x = patient.grid_x,
		y = patient.grid_y,
	}

	for bucket in 0 ..< defs.MAX_BUCKET_SIZE {
		count := caster.known_spell_counts[bucket]
		for i in 0 ..< count {
			name := caster.known_spells[bucket][i]
			data := catalog.magic_get(name)
			if data.effect_type != .Remove_Status || caster.mp.current < data.mp_cost {
				continue
			}

			best, found = healer_offer_cure(
				best,
				found,
				patient,
				stops,
				source,
				patient_at,
				line,
				.Remove_Status,
				name,
				-1,
				data.mp_cost,
				data.distance_range,
				data.effect_type,
				.None,
			)
		}
	}

	for slot in 0 ..< defs.MAX_BUCKET_SIZE {
		held := caster.items[slot]
		if unit_pkg.item_slot_is_empty(held) {
			continue
		}

		data := catalog.item_get(held.name)
		if data.type != .Consumable || data.effect_type != .RemovePoison {
			continue
		}

		best, found = healer_offer_cure(
			best,
			found,
			patient,
			stops,
			source,
			patient_at,
			line,
			.Use_Item,
			.NoSpell,
			slot,
			0,
			data.distance_range,
			.None,
			data.effect_type,
		)
	}

	return
}

@(private = "file")
healer_offer_cure :: proc(
	best: Healer_Choice,
	found: bool,
	patient: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source, patient_at: game_pkg.Grid_Coord,
	line: Healer_Line,
	action: defs.AI_Action,
	spell: defs.Magic_Name,
	item_slot: int,
	mp_cost: int,
	reach: defs.Tile_Range,
	spell_effect: defs.Magic_Effect,
	item_effect: defs.Item_Effect,
) -> (
	Healer_Choice,
	bool,
) {
	cleared := healer_cleared_count(patient, spell_effect, item_effect)
	if cleared == 0 {
		return best, found
	}

	stance, stance_ok := healer_stance(stops, source, patient_at, reach, line)
	if !stance_ok {
		return best, found
	}

	choice := Healer_Choice {
		action    = action,
		spell     = spell,
		item_slot = item_slot,
		effect    = cleared,
		mp_cost   = mp_cost,
		stance    = stance,
		covers    = false,
	}
	return healer_offer(best, found, source, choice, true)
}

@(private = "file")
healer_cleared_count :: proc(
	patient: ^unit_pkg.Unit,
	spell_effect: defs.Magic_Effect,
	item_effect: defs.Item_Effect,
) -> int {
	cleared := 0
	for i in 0 ..< patient.status_count {
		kind := patient.status_effects[i].type
		if !unit_pkg.status_is_debuff(kind) {
			continue
		}

		if spell_effect == .Remove_Status || (item_effect == .RemovePoison && kind == .Poison) {
			cleared += 1
		}
	}

	return cleared
}

@(private = "file")
healer_has_debuff :: proc(unit: ^unit_pkg.Unit) -> bool {
	for i in 0 ..< unit.status_count {
		if unit_pkg.status_is_debuff(unit.status_effects[i].type) {
			return true
		}
	}

	return false
}

@(private = "file")
healer_is_friendly :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly == caster.friendly
}

@(private = "file")
healer_insert_afflicted :: proc(afflicted: ^[dynamic]^unit_pkg.Unit, unit: ^unit_pkg.Unit) {
	for i in 0 ..< len(afflicted) {
		here := game_pkg.Grid_Coord {
			x = unit.grid_x,
			y = unit.grid_y,
		}
		there := game_pkg.Grid_Coord {
			x = afflicted[i].grid_x,
			y = afflicted[i].grid_y,
		}
		if healer_coord_before(here, there) {
			inject_at(afflicted, i, unit)
			return
		}
	}

	append(afflicted, unit)
}

@(private = "file")
healer_offer_fields :: proc(
	action: defs.AI_Action,
	spell: defs.Magic_Name,
	item_slot: int,
	effect: int,
	mp_cost: int,
	stops: []game_pkg.Grid_Coord,
	source, patient: game_pkg.Grid_Coord,
	reach: defs.Tile_Range,
	line: Healer_Line,
	missing: int,
) -> (
	choice: Healer_Choice,
	ok: bool,
) {
	stance, stance_ok := healer_stance(stops, source, patient, reach, line)
	if !stance_ok {
		return
	}

	choice = Healer_Choice {
		action    = action,
		spell     = spell,
		item_slot = item_slot,
		effect    = effect,
		mp_cost   = mp_cost,
		stance    = stance,
		covers    = effect >= missing,
	}
	ok = true
	return
}

@(private = "file")
healer_offer :: proc(
	best: Healer_Choice,
	found: bool,
	source: game_pkg.Grid_Coord,
	choice: Healer_Choice,
	ok: bool,
) -> (
	Healer_Choice,
	bool,
) {
	if !ok {
		return best, found
	}

	if !found || healer_choice_better(choice, best, source) {
		return choice, true
	}

	return best, found
}

@(private = "file")
healer_choice_better :: proc(next, best: Healer_Choice, source: game_pkg.Grid_Coord) -> bool {
	if next.covers != best.covers {
		return next.covers
	}

	if next.covers {
		if next.mp_cost != best.mp_cost {
			return next.mp_cost < best.mp_cost
		}

		if next.effect != best.effect {
			return next.effect < best.effect
		}
	} else {
		if next.effect != best.effect {
			return next.effect > best.effect
		}

		if next.mp_cost != best.mp_cost {
			return next.mp_cost < best.mp_cost
		}
	}

	next_here := next.stance == source
	best_here := best.stance == source
	if next_here != best_here {
		return next_here
	}

	return false
}

@(private = "file")
healer_stance :: proc(
	stops: []game_pkg.Grid_Coord,
	source, patient: game_pkg.Grid_Coord,
	reach: defs.Tile_Range,
	line: Healer_Line,
) -> (
	chosen: game_pkg.Grid_Coord,
	ok: bool,
) {
	if healer_in_reach(source, patient, reach) {
		return source, true
	}

	chosen_dist := 0
	chosen_behind := false
	for stop in stops {
		if !healer_in_reach(stop, patient, reach) {
			continue
		}

		dist := healer_manhattan(stop.x, stop.y, patient.x, patient.y)
		behind := healer_stop_behind(stop, line)
		if !ok || healer_stance_better(stop, chosen, dist, chosen_dist, behind, chosen_behind) {
			chosen = stop
			chosen_dist = dist
			chosen_behind = behind
			ok = true
		}
	}

	return
}

@(private = "file")
healer_stance_better :: proc(
	candidate, best: game_pkg.Grid_Coord,
	candidate_dist, best_dist: int,
	candidate_behind, best_behind: bool,
) -> bool {
	if candidate_behind != best_behind {
		return candidate_behind
	}

	if candidate_dist != best_dist {
		return candidate_dist < best_dist
	}

	return healer_coord_before(candidate, best)
}

@(private = "file")
healer_stop_behind :: proc(stop: game_pkg.Grid_Coord, line: Healer_Line) -> bool {
	if !line.has {
		return true
	}

	return healer_manhattan(stop.x, stop.y, line.threat.x, line.threat.y) > line.front_dist
}

@(private = "file")
healer_in_reach :: proc(from, to: game_pkg.Grid_Coord, reach: defs.Tile_Range) -> bool {
	dist := healer_manhattan(from.x, from.y, to.x, to.y)
	return dist >= int(reach.min) && dist <= int(reach.max)
}

@(private = "file")
healer_patrol :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	stops: []game_pkg.Grid_Coord,
	source: game_pkg.Grid_Coord,
	line: Healer_Line,
) -> game_pkg.Grid_Coord {
	friendlies := make([dynamic]^unit_pkg.Unit, context.temp_allocator)
	for unit in game.units {
		if healer_is_other_friendly(caster, unit) {
			append(&friendlies, unit)
		}
	}

	if len(friendlies) == 0 || len(stops) == 0 {
		return source
	}

	centroid := healer_centroid(friendlies[:])
	if !line.has {
		return healer_pick_stop(stops, source, centroid, true)
	}

	behind := make([dynamic]game_pkg.Grid_Coord, context.temp_allocator)
	for stop in stops {
		if healer_stop_behind(stop, line) {
			append(&behind, stop)
		}
	}

	if len(behind) > 0 {
		return healer_pick_stop(behind[:], source, centroid, true)
	}

	return healer_pick_stop(stops, source, line.threat, false)
}

@(private = "file")
healer_centroid :: proc(friendlies: []^unit_pkg.Unit) -> game_pkg.Grid_Coord {
	sum_x := 0
	sum_y := 0
	for unit in friendlies {
		sum_x += unit.grid_x
		sum_y += unit.grid_y
	}

	count := len(friendlies)
	return game_pkg.Grid_Coord{x = sum_x / count, y = sum_y / count}
}

// lower_better picks the smaller Manhattan score. Otherwise the larger one.
@(private = "file")
healer_pick_stop :: proc(
	stops: []game_pkg.Grid_Coord,
	source, goal: game_pkg.Grid_Coord,
	lower_better: bool,
) -> game_pkg.Grid_Coord {
	chosen := source
	chosen_score := 0
	chosen_set := false
	for stop in stops {
		score := healer_manhattan(stop.x, stop.y, goal.x, goal.y)
		if !chosen_set ||
		   healer_score_better(stop, chosen, source, score, chosen_score, lower_better) {
			chosen = stop
			chosen_score = score
			chosen_set = true
		}
	}

	return chosen
}

@(private = "file")
healer_score_better :: proc(
	candidate, best, source: game_pkg.Grid_Coord,
	candidate_score, best_score: int,
	lower_better: bool,
) -> bool {
	if candidate_score != best_score {
		if lower_better {
			return candidate_score < best_score
		}

		return candidate_score > best_score
	}

	if candidate == source {
		return best != source
	}

	if best == source {
		return false
	}

	return healer_coord_before(candidate, best)
}

@(private = "file")
healer_front_line :: proc(game: ^game_pkg.Game, caster: ^unit_pkg.Unit) -> Healer_Line {
	line: Healer_Line
	found := false
	best_dist := 0
	best_friendly: game_pkg.Grid_Coord
	best_enemy: game_pkg.Grid_Coord
	for friendly in game.units {
		if !healer_is_other_friendly(caster, friendly) {
			continue
		}

		friendly_at := game_pkg.Grid_Coord {
			x = friendly.grid_x,
			y = friendly.grid_y,
		}
		for enemy in game.units {
			if !healer_is_foe(caster, enemy) {
				continue
			}

			enemy_at := game_pkg.Grid_Coord {
				x = enemy.grid_x,
				y = enemy.grid_y,
			}
			dist := healer_manhattan(friendly_at.x, friendly_at.y, enemy_at.x, enemy_at.y)
			better := !found || dist < best_dist
			if found && dist == best_dist {
				better =
					healer_coord_before(friendly_at, best_friendly) ||
					(friendly_at == best_friendly && healer_coord_before(enemy_at, best_enemy))
			}

			if !better {
				continue
			}

			found = true
			best_dist = dist
			best_friendly = friendly_at
			best_enemy = enemy_at
			line.has = true
			line.threat = enemy_at
			line.front_dist = dist
		}
	}

	return line
}

@(private = "file")
healer_stops :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	source: game_pkg.Grid_Coord,
) -> [dynamic]game_pkg.Grid_Coord {
	game_pkg.grid_calculate_unit_movement_range(&game.grid, caster)
	stops := make([dynamic]game_pkg.Grid_Coord, context.temp_allocator)
	for coord in game.grid.range_coords {
		if healer_can_stop(game, coord, source) {
			append(&stops, coord)
		}
	}

	if len(stops) == 0 {
		append(&stops, source)
	}

	return stops
}

@(private = "file")
healer_can_stop :: proc(game: ^game_pkg.Game, coord, source: game_pkg.Grid_Coord) -> bool {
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
healer_is_other_friendly :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || other == caster {
		return false
	}

	if !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly == caster.friendly
}

@(private = "file")
healer_is_foe :: proc(caster, other: ^unit_pkg.Unit) -> bool {
	if other == nil || other == caster {
		return false
	}

	if !other.on_map || unit_pkg.is_dead(other) {
		return false
	}

	return other.friendly != caster.friendly
}

@(private = "file")
healer_manhattan :: proc(ax, ay, bx, by: int) -> int {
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
healer_coord_before :: proc(a, b: game_pkg.Grid_Coord) -> bool {
	if a.y != b.y {
		return a.y < b.y
	}

	return a.x < b.x
}
