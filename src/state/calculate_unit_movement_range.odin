package state

import "core:fmt"
import "core:log"

import game_pkg "../game"
import unit_pkg "../unit"

import "../defs"
import "../sprites"
import "../timers"

@(private)
calculate_unit_movement_range_enter :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return
	}

	game.state_scratch.is_poisoned = unit_pkg.has_status(current, .Poison)
	game.state_scratch.is_sleeping = unit_pkg.has_status(current, .Sleep)
	timers.countdown_timer_init(
		&game.state_scratch.countdown,
		defs.ANIMATIONS.switch_state_countdown,
	)

	if game.state_scratch.is_poisoned || game.state_scratch.is_sleeping {
		timers.countdown_timer_reset(&game.state_scratch.countdown)
		timers.countdown_timer_start(&game.state_scratch.countdown)
	} else {
		calculate_unit_movement_range_proceed(game)
	}
}

@(private)
calculate_unit_movement_range_exit :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

}

@(private)
calculate_unit_movement_range_handle_input :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	if game_pkg.input_confirm_press() {
		timers.countdown_timer_stop(&game.state_scratch.countdown)
	}
}

@(private = "file")
calculate_unit_movement_range_proceed :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return
	}

	if ai_role_take_turn(game) {
		return
	}

	game_pkg.grid_calculate_unit_movement_range(&game.grid, current)
	state_change(game, .UnitMoving)
}

@(private)
calculate_unit_movement_range_update :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	timers.countdown_timer_tick(&game.state_scratch.countdown)
	timers.flip_flop_tick(&game.overworld_idle_flip_flop)

	if !(game.state_scratch.is_poisoned || game.state_scratch.is_sleeping) {
		return
	}

	if game.state_scratch.countdown.is_active {
		return
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return
	}

	// Poison is always processed, even if unit is sleeping.
	if game.state_scratch.is_poisoned {
		game.state_scratch.is_poisoned = false
		unit_pkg.process_poison(current)
		if unit_pkg.is_dead(current) {
			game_pkg.game_set_first_unit_died_from_poison(game, current)
			state_change(game, .AnimateUnitDeaths)
			return
		}
	}

	// if unit is sleeping, do not process any other status effects after (except for poison).
	if game.state_scratch.is_sleeping {
		game.state_scratch.is_sleeping = false
		unit_pkg.process_sleep(current)
		state_change(game, .EndTurn)
		return
	}

	unit_pkg.process_shield(current)
	unit_pkg.process_blind(current)
	unit_pkg.process_boost(current)
	unit_pkg.process_quick(current)
	unit_pkg.process_slow(current)
	unit_pkg.process_muddle(current)

	calculate_unit_movement_range_proceed(game)
}

@(private)
calculate_unit_movement_range_draw :: proc(game: ^game_pkg.Game, scale: f32) {
	if game == nil {
		log.panic("game is nil.")
	}

	state_draw_map(game, scale, true, false)
	current := game_pkg.game_current_unit(game)
	if current == nil {
		return
	}

	box := defs.WORLD_MAP.positions.no_target_message_box
	if game.state_scratch.is_poisoned {
		sprites.renderer_draw_battle_menu_message(
			scale,
			fmt.tprintf("%s suffers poison damage.", defs.name_display(current.name)),
			box,
		)
	}

	if game.state_scratch.is_sleeping {
		message := fmt.tprintf("%s is sleeping.", defs.name_display(current.name))
		if unit_pkg.status_duration_remaining(current, .Sleep) <= 0 {
			message = fmt.tprintf("%s has awoken.", defs.name_display(current.name))
		}

		sprites.renderer_draw_battle_menu_message(scale, message, box)
	}
}
