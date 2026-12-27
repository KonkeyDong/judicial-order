package state

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_ai_walk_slides_then_attacks :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	attacker, defender := ai_walk_test_units(&game, 4, 4, 7, 4, 2)
	defer unit_pkg.destroy(attacker)
	defer unit_pkg.destroy(defender)

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)
	testing.expect_value(test, game.highlight.current_position, unit_pkg.tile_pixel(attacker))

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause * 0.5)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)

	ai_moving_advance(&game, pause)
	testing.expect(test, attacker.is_animating)
	testing.expect_value(test, attacker.facing_direction, defs.Direction.Right)
	testing.expect_value(test, attacker.grid_x, 5)
	testing.expect_value(test, attacker.grid_y, 4)
	start_x := f32(4 * defs.TILE_SIZE)
	next_x := f32(5 * defs.TILE_SIZE)
	testing.expect_value(test, attacker.world_position.x, start_x)
	testing.expect_value(test, attacker.world_position.y, f32(4 * defs.TILE_SIZE))

	ai_moving_advance(&game, defs.ANIMATIONS.movement_duration * 0.25)
	testing.expect(test, attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 5)
	testing.expect(test, attacker.world_position.x > start_x)
	testing.expect(test, attacker.world_position.x < next_x)

	ai_moving_advance(&game, defs.ANIMATIONS.movement_duration)
	testing.expect(test, attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 6)
	testing.expect_value(test, attacker.world_position.x, next_x)

	ai_moving_advance(&game, defs.ANIMATIONS.movement_duration)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 6)
	testing.expect_value(test, attacker.grid_y, 4)
	testing.expect_value(test, attacker.world_position.x, f32(6 * defs.TILE_SIZE))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.highlight.current_position, unit_pkg.tile_pixel(attacker))
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(defender))
	testing.expect(test, !game.highlight.animation_complete)
	testing.expect(test, !game.contexts.attack_context.active)

	ai_moving_advance(&game, 0.05)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, game.highlight.current_position.x > unit_pkg.tile_pixel(attacker).x)
	testing.expect(test, game.highlight.current_position.x < unit_pkg.tile_pixel(defender).x)

	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.EnterBattleScreen)
	testing.expect(test, game.contexts.attack_context.active)
	testing.expect(test, game.contexts.attack_context.defender == defender)
}

@(test)
test_ai_walk_slides_then_stays :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	attacker, defender := ai_walk_test_units(&game, 4, 4, 8, 4, 1)
	defer unit_pkg.destroy(attacker)
	defer unit_pkg.destroy(defender)

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)

	ai_moving_advance(&game, defs.ANIMATIONS.ai_action_delay)
	testing.expect(test, attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 5)
	testing.expect_value(test, attacker.world_position.x, f32(4 * defs.TILE_SIZE))

	ai_moving_advance(&game, defs.ANIMATIONS.movement_duration)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 5)
	testing.expect_value(test, attacker.grid_y, 4)
	testing.expect_value(test, attacker.world_position.x, f32(5 * defs.TILE_SIZE))
	testing.expect_value(test, game.state, defs.State_Kind.TransitionSelectorToNextUnit)
	testing.expect(test, !game.contexts.attack_context.active)
}

@(test)
test_ai_attack_in_place_skips_walk :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	attacker, defender := ai_walk_test_units(&game, 4, 4, 5, 4, 0)
	defer unit_pkg.destroy(attacker)
	defer unit_pkg.destroy(defender)

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)
	testing.expect_value(test, attacker.grid_y, 4)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, !game.contexts.attack_context.active)

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, game.highlight.current_position, unit_pkg.tile_pixel(attacker))
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(defender))
	testing.expect(test, !game.contexts.attack_context.active)

	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.EnterBattleScreen)
	testing.expect(test, game.contexts.attack_context.defender == defender)
}

@(test)
test_ai_walk_without_path_ends_turn :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	attacker, defender := ai_walk_test_units(&game, 4, 4, 7, 4, 1)
	defer unit_pkg.destroy(attacker)
	defer unit_pkg.destroy(defender)

	game.contexts.ai_plan = game_pkg.AI_Plan {
		source = {x = 4, y = 4},
		destination = {x = 6, y = 4},
		target = {x = 7, y = 4},
		action = .Attack,
	}
	testing.expect(test, ai_role_apply_plan(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)

	ai_moving_advance(&game, defs.ANIMATIONS.ai_action_delay)
	testing.expect(test, !attacker.is_animating)
	testing.expect_value(test, attacker.grid_x, 4)
	testing.expect_value(test, attacker.grid_y, 4)
	testing.expect_value(test, game.state, defs.State_Kind.TransitionSelectorToNextUnit)
	testing.expect(test, !game.contexts.attack_context.active)
}

@(private = "file")
ai_walk_test_units :: proc(
	game: ^game_pkg.Game,
	ax, ay, dx, dy, movement: int,
) -> (
	attacker, defender: ^unit_pkg.Unit,
) {
	data.init()
	attacker = data.make_unit(.Hale)
	defender = data.make_unit(.Hale)
	attacker.friendly = true
	attacker.ai_role = .Aggressive_Melee
	attacker.movement = movement
	defender.friendly = false
	game_pkg.game_add_unit(game, attacker, ax, ay)
	game_pkg.game_add_unit(game, defender, dx, dy)
	return
}
