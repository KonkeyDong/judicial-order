package state

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_ai_heal_in_place_casts :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	defer unit_pkg.combat_set_random(nil)
	caster, ally := healer_state_pair(&game, 8)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	game_pkg.game_test_install_rolls({100})

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, ally.hp.current, 8)
	testing.expect_value(test, caster.mp.current, 10)

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(ally))
	testing.expect_value(test, ally.hp.current, 8)
	testing.expect_value(test, caster.mp.current, 10)

	ai_moving_advance(&game, pause)
	// EndTurn's enter starts the next unit in the same call. The ally's role is None, so the turn lands in UnitMoving.
	testing.expect_value(test, game.state, defs.State_Kind.UnitMoving)
	testing.expect_value(test, ally.hp.current, 20)
	testing.expect_value(test, caster.mp.current, 7)
}

@(test)
test_ai_item_heal_opens_battle :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	caster, ally := healer_state_pair(&game, 12)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(ally)
	testing.expect(test, unit_pkg.add_item(caster, .Hotdog))

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.contexts.ai_plan.action, defs.AI_Action.Use_Item)

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(ally))

	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.EnterBattleScreen)
	testing.expect_value(test, game.battle_screen_mode, defs.Battle_Screen_Mode.ItemConsumable)
	testing.expect(test, game.contexts.item_context.active)
	testing.expect_value(test, game.contexts.item_context.item_slot_index, 0)
	testing.expect_value(test, game.contexts.item_context.target_count, 1)
	testing.expect(test, game.contexts.item_context.targets[0] == ally)
	testing.expect_value(test, ally.hp.current, 12)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.Hotdog)
}

@(test)
test_ai_detox_in_place_clears_debuff :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	caster, ally := healer_state_pair(&game, 20)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Blind)
	unit_pkg.apply_status(ally, .Boost)
	unit_pkg.learn_spell(caster, .Detox1)

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.contexts.ai_plan.action, defs.AI_Action.Remove_Status)
	testing.expect(test, unit_pkg.has_status(ally, .Blind))
	testing.expect_value(test, caster.mp.current, 10)

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(ally))
	testing.expect(test, unit_pkg.has_status(ally, .Blind))

	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.UnitMoving)
	testing.expect(test, !unit_pkg.has_status(ally, .Blind))
	testing.expect(test, unit_pkg.has_status(ally, .Boost))
	testing.expect_value(test, caster.mp.current, 7)
	testing.expect_value(test, ally.hp.current, 20)
}

@(private = "file")
healer_state_pair :: proc(game: ^game_pkg.Game, ally_hp: int) -> (caster, ally: ^unit_pkg.Unit) {
	data.init()
	caster = data.make_unit(.Hale)
	caster.friendly = true
	caster.ai_role = .Support_Healer
	caster.hp.current = 20
	caster.hp.max = 20
	caster.mp.current = 10
	caster.mp.max = 10
	caster.movement = 0
	game_pkg.game_add_unit(game, caster, 4, 4)

	ally = data.make_unit(.Hale)
	ally.friendly = true
	ally.hp.current = ally_hp
	ally.hp.max = 20
	ally.movement = 0
	game_pkg.game_add_unit(game, ally, 5, 4)
	return
}
