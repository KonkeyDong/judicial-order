package main

import "core:log"
import "core:mem"
import "core:os"

import "catalog"
import "data"
import "defs"
import "game"
import "sprites"
import "state"
import unit_pkg "unit"
import rl "vendor:raylib"

main :: proc() {
	context.logger = log.create_console_logger()
	defer log.destroy_console_logger(context.logger)

	options, parsed := program_parse_args(os.args)
	if options.help {
		program_print_help(os.args)
		return
	}

	if !parsed {
		return
	}

	program_set_log_level(options.log_level)
	log.infof("Logger level set to: %v", program_log_level_get())

	view := defs.window_view_from_scale(defs.WINDOW.scale)
	rl.InitWindow(view.width, view.height, "Judicial Order")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)

	program_init_databases()
	program_load_graphics()
	defer sprites.destroy()

	session: game.Game
	game.game_init(&session, game.GAME_STUB_WIDTH, game.GAME_STUB_HEIGHT)
	defer game.game_destroy(&session)
	program_apply_debug_draw(&session)

	catalog.init()
	data.init()
	hero := data.make_unit(.Sara)
	// judy := data.make_unit(.Judy)
	monster := data.make_unit(.MagistrateJudge)
	// monster.ai_role = .Aggressive_Melee // set AI Role here for testing

	unit_pkg.add_item(hero, .SmallBriefcase, auto_equip_weapon = true)
	unit_pkg.add_item(hero, .Hotdog)
	unit_pkg.add_item(hero, .Caviar)
	unit_pkg.add_item(hero, .FoisGras)
	// unit_pkg.learn_spell(judy, .Heal1)
	// unit_pkg.learn_spell(judy, .Blaze1)

	monster.hp.current = 1

	game.game_add_unit(&session, hero, 13, 10)
	// game.game_add_unit(session, judy, 2, 1)
	game.game_add_unit(&session, monster, 13, 12)

	if options.sprite_demo {
		session.state = .SpriteDemo
	}

	defer unit_pkg.destroy(hero)
	// defer unit_pkg.destroy(judy)
	defer unit_pkg.destroy(monster)
	state.state_enter(&session)

	for !rl.WindowShouldClose() {
		program_handle_global_input(&session)
		context.logger.lowest_level = program_log_level_get()
		program_update(&session)
		program_draw(&session)
		mem.free_all(context.temp_allocator)
	}
}
