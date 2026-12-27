package state

import "core:log"

import "../ai_roles"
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
	case .Stay:
		state_change(game, .AIMoving)
		return true
	case .None, .Heal, .Buff, .Debuff, .Remove_Status, .Use_Item, .Magic:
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
	case .Stay, .None, .Heal, .Buff, .Debuff, .Remove_Status, .Use_Item, .Magic:
		state_change(game, .TransitionSelectorToNextUnit)
	}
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
