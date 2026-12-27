package state

import game_pkg "../game"

import "core:log"

import "../defs"
import "../sprites"
import "../timers"

@(private)
message_notice_enter :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	timers.countdown_timer_reset(&game.state_scratch.countdown)

	if len(game.contexts.message_notice.message) == 0 {
		log.warn("MessageNotice: Message was empty. Returning immediately.")
		return_state := game.contexts.message_notice.return_state
		state_change(game, return_state)
		return
	}

	timers.oscillator_reset(&game.grid.range_tint)
	log.infof(
		"MessageNotice: \"%s\" → return to [%v].",
		game.contexts.message_notice.message,
		game.contexts.message_notice.return_state,
	)
}

@(private)
message_notice_exit :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	game_pkg.message_notice_reset(&game.contexts.message_notice)
}

@(private)
message_notice_handle_input :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	if game_pkg.input_dismiss_press() {
		message_notice_dismiss(game)
	}
}

@(private = "file")
message_notice_dismiss :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	return_state := game.contexts.message_notice.return_state
	state_change(game, return_state)
}

@(private)
message_notice_update :: proc(game: ^game_pkg.Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	timers.oscillator_tick(&game.grid.range_tint)
	timers.flip_flop_tick(&game.overworld_idle_flip_flop)
	timers.countdown_timer_tick(&game.state_scratch.countdown)

	if !game.state_scratch.countdown.is_active {
		log.info("MessageNotice: countdown exhausted.")
		message_notice_dismiss(game)
	}
}

@(private)
message_notice_draw :: proc(game: ^game_pkg.Game, scale: f32) {
	if game == nil {
		log.panic("game is nil.")
	}

	debug_draw := game.renderer.debug_draw
	camera := game.camera
	sprites.renderer_draw_background(scale, &game.grid, 255, debug_draw, camera)
	sprites.renderer_draw_range(scale, &game.grid, debug_draw, camera)
	sprites.renderer_draw_units(
		scale,
		game.units[:],
		game.overworld_idle_flip_flop.is_on,
		255,
		debug_draw,
		camera,
	)
	sprites.renderer_draw_battle_menu_message(
		scale,
		game.contexts.message_notice.message,
		defs.WORLD_MAP.positions.no_target_message_box,
	)
}
