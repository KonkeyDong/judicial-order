package state

import "core:log"

import "../ai_roles"
import "../catalog"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

// true means this role took the turn.
@(private)
ai_role_take_turn :: proc(game: ^game_pkg.Game) -> bool {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return false
	}

	switch current.ai_role {
	case .None:
		return false
	case .Aggressive_Melee:
		ai_roles.aggressive_melee_take_turn(game)
		return ai_role_apply_plan(game)
	case .Support_Healer:
		ai_roles.support_healer_take_turn(game)
		return ai_role_apply_plan(game)
	case .Aggressive_Magic:
		ai_roles.aggressive_magic_take_turn(game)
		return ai_role_apply_plan(game)
	}

	return false
}

@(private)
ai_role_apply_plan :: proc(game: ^game_pkg.Game) -> bool {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return false
	}

	plan := game.contexts.ai_plan
	switch plan.action {
	case .Attack:
		defender := ai_role_defender_at(game, plan.target, current)
		if defender == nil {
			state_change(game, .TransitionSelectorToNextUnit)
			return true
		}

		state_change(game, .AIMoving)
		return true
	case .Stay, .Heal, .Use_Item, .Magic, .Remove_Status:
		state_change(game, .AIMoving)
		return true
	case .None, .Buff, .Debuff:
		state_change(game, .TransitionSelectorToNextUnit)
		return true
	}

	return false
}

@(private)
ai_role_complete_move :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	plan := game.contexts.ai_plan
	switch plan.action {
	case .Attack:
		if !ai_role_at_destination(current, plan.destination) {
			state_change(game, .TransitionSelectorToNextUnit)
			return
		}

		defender := ai_role_defender_at(game, plan.target, current)
		if defender == nil {
			state_change(game, .TransitionSelectorToNextUnit)
			return
		}

		game.battle_screen_mode = .Combat
		game_pkg.attack_context_init(
			&game.contexts.attack_context,
			current,
			defender,
			game.renderer.debug_draw,
		)
		state_change(game, .EnterBattleScreen)
	case .Heal, .Remove_Status:
		ai_role_complete_heal(game, current, plan)
	case .Use_Item:
		ai_role_complete_item(game, current, plan)
	case .Magic:
		ai_role_complete_magic(game, current, plan)
	case .Stay, .None, .Buff, .Debuff:
		state_change(game, .TransitionSelectorToNextUnit)
	}
}

@(private)
ai_role_complete_heal :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	plan: game_pkg.AI_Plan,
) {
	if !ai_role_at_destination(caster, plan.destination) {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	patient := ai_role_ally_at(game, plan.target, caster)
	if patient == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	spell := catalog.magic_get(plan.spell)
	game_pkg.grid_calculate_spell_effect_range(&game.grid, patient, spell)
	aoe := game_pkg.grid_units_in_range(&game.grid)
	defer delete(aoe)

	targets: [defs.MAX_CONTEXT_TARGETS]^unit_pkg.Unit
	count := 0
	for unit in aoe {
		if unit == nil || unit.friendly != caster.friendly {
			continue
		}

		if count >= len(targets) {
			break
		}

		targets[count] = unit
		count += 1
	}

	if count == 0 {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	game_pkg.magic_context_init(&game.contexts.magic_context, caster, targets[:count], &game.grid)
	game_pkg.magic_context_cast(&game.contexts.magic_context, plan.spell)
	state_change(game, .AnimateUnitDeaths)
}

@(private)
ai_role_show_magic_range :: proc(game: ^game_pkg.Game, center: ^unit_pkg.Unit) {
	if game == nil {
		log.panic("game is nil.")
	}

	if center == nil {
		return
	}

	spell := catalog.magic_get(game.contexts.ai_plan.spell)
	game_pkg.grid_calculate_spell_effect_range(&game.grid, center, spell)
}

@(private)
ai_role_complete_magic :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	plan: game_pkg.AI_Plan,
) {
	if !ai_role_at_destination(caster, plan.destination) {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	center := ai_role_defender_at(game, plan.target, caster)
	if center == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	spell := catalog.magic_get(plan.spell)
	game_pkg.grid_calculate_spell_effect_range(&game.grid, center, spell)
	aoe := game_pkg.grid_units_in_range(&game.grid)
	defer delete(aoe)

	targets: [defs.MAX_CONTEXT_TARGETS]^unit_pkg.Unit
	count := 0
	for unit in aoe {
		if unit == nil || unit.friendly == caster.friendly || unit_pkg.is_dead(unit) {
			continue
		}

		if count >= len(targets) {
			break
		}

		targets[count] = unit
		count += 1
	}

	if count == 0 {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	game_pkg.magic_context_init(&game.contexts.magic_context, caster, targets[:count], &game.grid)
	from_item := plan.item_slot >= 0
	game_pkg.magic_context_cast(&game.contexts.magic_context, plan.spell, from_item)
	if from_item {
		unit_pkg.item_apply_spell_item_durability(caster, plan.item_slot)
	}

	state_change(game, .AnimateUnitDeaths)
}

@(private)
ai_role_complete_item :: proc(
	game: ^game_pkg.Game,
	caster: ^unit_pkg.Unit,
	plan: game_pkg.AI_Plan,
) {
	if !ai_role_at_destination(caster, plan.destination) {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	patient := ai_role_ally_at(game, plan.target, caster)
	if patient == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	targets := [1]^unit_pkg.Unit{patient}
	game_pkg.item_context_init(
		&game.contexts.item_context,
		caster,
		targets[:],
		&game.grid,
		plan.item_slot,
	)
	game.battle_screen_mode = .ItemConsumable
	state_change(game, .EnterBattleScreen)
}

@(private)
ai_role_at_destination :: proc(unit: ^unit_pkg.Unit, destination: game_pkg.Grid_Coord) -> bool {
	if destination.x < 0 || destination.y < 0 {
		return true
	}

	return unit.grid_x == destination.x && unit.grid_y == destination.y
}

@(private)
ai_role_defender_at :: proc(
	game: ^game_pkg.Game,
	target: game_pkg.Grid_Coord,
	attacker: ^unit_pkg.Unit,
) -> ^unit_pkg.Unit {
	for candidate in game.units {
		if candidate == nil || candidate == attacker {
			continue
		}

		if !candidate.on_map || unit_pkg.is_dead(candidate) {
			continue
		}

		if candidate.friendly == attacker.friendly {
			continue
		}

		if candidate.grid_x == target.x && candidate.grid_y == target.y {
			return candidate
		}
	}

	return nil
}

@(private)
ai_role_ally_at :: proc(
	game: ^game_pkg.Game,
	target: game_pkg.Grid_Coord,
	caster: ^unit_pkg.Unit,
) -> ^unit_pkg.Unit {
	for candidate in game.units {
		if candidate == nil {
			continue
		}

		if !candidate.on_map || unit_pkg.is_dead(candidate) {
			continue
		}

		if candidate.friendly != caster.friendly {
			continue
		}

		if candidate.grid_x == target.x && candidate.grid_y == target.y {
			return candidate
		}
	}

	return nil
}
