package state

import "core:log"

import "../defs"
import game_pkg "../game"
import "../timers"
import unit_pkg "../unit"
import rl "vendor:raylib"

// Player UnitMoving reads keys and confirm. This walk follows the plan, then the action.
@(private)
ai_moving_enter :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	log.debug("AIMoving::Enter() called.")
	current := game_pkg.game_current_unit(game)
	if current == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	game_pkg.game_initialize_highlight(game)
	game_pkg.grid_calculate_unit_movement_range(&game.grid, current)

	destination := game.contexts.ai_plan.destination
	game.state_scratch.ai_walk_count = 0
	game.state_scratch.ai_walk_index = 0
	if !ai_role_at_destination(current, destination) {
		game.state_scratch.ai_walk_count = game_pkg.grid_movement_path(
			&game.grid,
			current,
			destination,
			game.state_scratch.ai_walk_path[:],
		)
		game.state_scratch.ai_walk_index = 1
		if game.state_scratch.ai_walk_count < 2 {
			log.debugf("AI walk has no path to (%d, %d).", destination.x, destination.y)
			game.state_scratch.ai_walk_count = 0
		}
	}

	game.state_scratch.ai_aiming = false
	game.state_scratch.ai_wait = defs.ANIMATIONS.ai_action_delay
}

@(private)
ai_moving_exit :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	game.state_scratch.ai_walk_count = 0
	game.state_scratch.ai_walk_index = 0
	game.state_scratch.ai_wait = 0
	game.state_scratch.ai_aiming = false
}

@(private)
ai_moving_handle_input :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}
}

@(private)
ai_moving_update :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	timers.oscillator_tick(&game.grid.range_tint)
	timers.flip_flop_tick(&game.overworld_idle_flip_flop)
	ai_moving_advance(game, rl.GetFrameTime())
}

@(private)
ai_moving_advance :: proc(game: ^game_pkg.Game, delta_time: f32) {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	if current.is_animating {
		unit_pkg.update_movement(current, delta_time)
		if current.is_animating {
			return
		}
	}

	scratch := &game.state_scratch
	if scratch.ai_aiming {
		game_pkg.game_update_highlight(game, delta_time)
		scratch.ai_wait -= delta_time
		if scratch.ai_wait > 0 {
			return
		}

		// Landing on the target marks the slide complete on the following update.
		if !game.highlight.animation_complete {
			game_pkg.game_update_highlight(game, 0)
		}

		if !game.highlight.animation_complete {
			return
		}

		ai_role_complete_move(game)
		return
	}

	if scratch.ai_wait > 0 {
		scratch.ai_wait -= delta_time
		if scratch.ai_wait > 0 {
			return
		}

		if !current.is_animating {
			unit_pkg.reset_starting_world_position(current)
		}

		if ai_moving_take_step(game) {
			return
		}

		ai_moving_ready(game)
		return
	}

	if ai_role_at_destination(current, game.contexts.ai_plan.destination) {
		ai_moving_ready(game)
		return
	}

	if !ai_moving_take_step(game) {
		ai_role_complete_move(game)
	}
}

// The unit is in place. Slide the box onto the attack or heal target, then act after the pause.
@(private)
ai_moving_ready :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	plan := game.contexts.ai_plan
	if !ai_role_at_destination(current, plan.destination) {
		ai_role_complete_move(game)
		return
	}

	target: ^unit_pkg.Unit
	switch plan.action {
	case .Attack, .Magic:
		target = ai_role_defender_at(game, plan.target, current)
	case .Heal, .Use_Item, .Remove_Status:
		target = ai_role_ally_at(game, plan.target, current)
	case .Stay, .None, .Buff, .Debuff:
		ai_role_complete_move(game)
		return
	}

	if target == nil {
		state_change(game, .TransitionSelectorToNextUnit)
		return
	}

	game_pkg.game_initialize_highlight(game)
	game_pkg.game_set_highlight_target(game, target)
	if plan.action == .Magic {
		ai_role_show_magic_range(game, target)
	}

	game.state_scratch.ai_aiming = true
	game.state_scratch.ai_wait = defs.ANIMATIONS.ai_action_delay
}

@(private)
ai_moving_draw :: proc(game: ^game_pkg.Game, scale: f32) {
	if game == nil {
		log.panic("game is nil.")
	}

	show_box := game.state_scratch.ai_aiming || game.state_scratch.ai_wait > 0
	state_draw_map(game, scale, true, show_box)
}

@(private)
ai_moving_take_step :: proc(game: ^game_pkg.Game) -> bool {
	current := game_pkg.game_current_unit(game)
	if current == nil || current.is_animating {
		return false
	}

	scratch := &game.state_scratch
	if scratch.ai_walk_index <= 0 || scratch.ai_walk_index >= scratch.ai_walk_count {
		return false
	}

	previous := scratch.ai_walk_path[scratch.ai_walk_index - 1]
	if current.grid_x != previous.x || current.grid_y != previous.y {
		return false
	}

	next := scratch.ai_walk_path[scratch.ai_walk_index]
	direction, ok := ai_moving_direction(previous, next)
	if !ok {
		return false
	}

	if !game_pkg.grid_move_unit_in_direction(&game.grid, current, direction) {
		log.debugf("AI walk blocked at (%d, %d).", current.grid_x, current.grid_y)
		return false
	}

	scratch.ai_walk_index += 1
	return true
}

@(private = "file")
ai_moving_direction :: proc(
	from, to: game_pkg.Grid_Coord,
) -> (
	direction: defs.Direction,
	ok: bool,
) {
	if to.x == from.x && to.y == from.y - 1 {
		return .Up, true
	}

	if to.x == from.x && to.y == from.y + 1 {
		return .Down, true
	}

	if to.x == from.x - 1 && to.y == from.y {
		return .Left, true
	}

	if to.x == from.x + 1 && to.y == from.y {
		return .Right, true
	}

	return .Down, false
}
