package state

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_ai_magic_in_place_casts :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	defer unit_pkg.combat_set_random(nil)
	caster, enemy := magic_state_pair(&game, 20)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	game_pkg.game_test_install_rolls({100})

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, enemy.hp.current, 20)
	testing.expect_value(test, caster.mp.current, 10)

	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AIMoving)
	testing.expect_value(test, game.highlight.target_position, unit_pkg.tile_pixel(enemy))
	testing.expect_value(test, enemy.hp.current, 20)
	testing.expect_value(test, caster.mp.current, 10)

	ai_moving_advance(&game, pause)
	// EndTurn's enter starts the next unit in the same call. That unit's role is None.
	testing.expect_value(test, game.state, defs.State_Kind.UnitMoving)
	testing.expect_value(test, enemy.hp.current, 13)
	testing.expect_value(test, caster.mp.current, 8)
}

@(test)
test_ai_magic_bolt_hits_enemies_only :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	defer unit_pkg.combat_set_random(nil)
	data.init()
	caster := magic_state_unit(&game, true, 4, 4, 20, 10)
	defer unit_pkg.destroy(caster)
	near := magic_state_unit(&game, false, 5, 4, 20, 0)
	defer unit_pkg.destroy(near)
	far := magic_state_unit(&game, false, 6, 4, 20, 0)
	defer unit_pkg.destroy(far)
	ally := magic_state_unit(&game, true, 5, 5, 20, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Bolt1)
	game_pkg.game_test_install_rolls({100, 100})

	testing.expect(test, ai_role_take_turn(&game))
	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.UnitMoving)
	testing.expect_value(test, near.hp.current, 8)
	testing.expect_value(test, far.hp.current, 8)
	testing.expect_value(test, ally.hp.current, 20)
	testing.expect_value(test, caster.mp.current, 2)
}

@(test)
test_ai_magic_desoul_drops_the_enemy :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	caster, enemy := magic_state_pair(&game, 15)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Desoul1)

	testing.expect(test, ai_role_take_turn(&game))
	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.AnimateUnitDeaths)
	testing.expect_value(test, enemy.hp.current, 0)
	testing.expect_value(test, caster.mp.current, 2)
}

@(test)
test_ai_magic_spell_item_casts_without_mp :: proc(test: ^testing.T) {
	game := game_pkg.test_game_full()
	defer game_pkg.game_destroy(&game)
	defer unit_pkg.combat_set_random(nil)
	caster, enemy := magic_state_pair(&game, 20)
	defer unit_pkg.destroy(caster)
	defer unit_pkg.destroy(enemy)
	caster.job = {.Gladiator}
	caster.mp.current = 0
	testing.expect(test, unit_pkg.add_item(caster, .HouseGavel))
	game_pkg.game_test_install_rolls({100, 1})

	testing.expect(test, ai_role_take_turn(&game))
	testing.expect_value(test, game.contexts.ai_plan.spell, defs.Magic_Name.Blaze2)
	testing.expect_value(test, game.contexts.ai_plan.item_slot, 0)
	pause := defs.ANIMATIONS.ai_action_delay
	ai_moving_advance(&game, pause)
	ai_moving_advance(&game, pause)
	testing.expect_value(test, game.state, defs.State_Kind.UnitMoving)
	testing.expect_value(test, enemy.hp.current, 12)
	testing.expect_value(test, caster.mp.current, 0)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.HouseGavel)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).damaged, false)
}

@(private = "file")
magic_state_pair :: proc(game: ^game_pkg.Game, enemy_hp: int) -> (caster, enemy: ^unit_pkg.Unit) {
	data.init()
	caster = magic_state_unit(game, true, 4, 4, 20, 10)
	enemy = magic_state_unit(game, false, 5, 4, enemy_hp, 0)
	return
}

@(private = "file")
magic_state_unit :: proc(
	game: ^game_pkg.Game,
	friendly: bool,
	x, y, hp, mp: int,
) -> ^unit_pkg.Unit {
	person := data.make_unit(.Hale)
	person.friendly = friendly
	if len(game.units) == 0 {
		person.ai_role = .Aggressive_Magic
	}

	person.hp.current = hp
	person.hp.max = max(hp, 1)
	person.mp.current = mp
	person.mp.max = max(mp, 1)
	person.movement = 0
	game_pkg.game_add_unit(game, person, x, y)
	return person
}
