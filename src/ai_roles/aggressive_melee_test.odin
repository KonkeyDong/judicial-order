package ai_roles

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_aggressive_melee_adjacent_attacks_in_place :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 0)
	defer unit_pkg.destroy(attacker)
	defender := melee_test_add(&session, false, 5, 4, 1, 5, 15, 0)
	defer unit_pkg.destroy(defender)

	aggressive_melee_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Attack)
	testing.expect_value(test, plan.source, game_pkg.Grid_Coord{x = 4, y = 4})
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_melee_steps_into_weapon_range :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 1)
	defer unit_pkg.destroy(attacker)
	defender := melee_test_add(&session, false, 6, 4, 1, 5, 15, 0)
	defer unit_pkg.destroy(defender)

	aggressive_melee_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Attack)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 5, y = 4})
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 6, y = 4})
}

@(test)
test_aggressive_melee_stay_closer_when_out_of_range :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 1)
	defer unit_pkg.destroy(attacker)
	defender := melee_test_add(&session, false, 8, 4, 1, 5, 15, 0)
	defer unit_pkg.destroy(defender)

	aggressive_melee_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 5, y = 4})
	testing.expect_value(test, plan.target, game_pkg.AI_PLAN_COORD_INVALID)
}

@(test)
test_aggressive_melee_prefers_a_kill :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 0)
	defer unit_pkg.destroy(attacker)
	killable := melee_test_add(&session, false, 5, 4, 1, 5, 3, 0)
	defer unit_pkg.destroy(killable)
	healthy := melee_test_add(&session, false, 4, 5, 1, 5, 15, 0)
	defer unit_pkg.destroy(healthy)

	aggressive_melee_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_melee_prefers_higher_damage :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 0)
	defer unit_pkg.destroy(attacker)
	armored := melee_test_add(&session, false, 5, 4, 1, 5, 30, 0)
	defer unit_pkg.destroy(armored)
	exposed := melee_test_add(&session, false, 4, 5, 1, 0, 30, 0)
	defer unit_pkg.destroy(exposed)

	aggressive_melee_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 4, y = 5})
}

@(test)
test_aggressive_melee_prefers_main_character_on_a_tie :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 0)
	defer unit_pkg.destroy(attacker)
	mook := melee_test_add(&session, false, 5, 4, 1, 5, 30, 0)
	defer unit_pkg.destroy(mook)
	lead := melee_test_add(&session, false, 4, 5, 1, 5, 30, 0)
	defer unit_pkg.destroy(lead)
	lead.main_character = true

	aggressive_melee_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 4, y = 5})
}

@(test)
test_aggressive_melee_blind_is_not_a_sure_kill :: proc(test: ^testing.T) {
	session := melee_test_game()
	defer game_pkg.game_destroy(&session)
	attacker := melee_test_add(&session, true, 4, 4, 10, 5, 15, 0)
	defer unit_pkg.destroy(attacker)
	unit_pkg.apply_status(attacker, .Blind)
	bait := melee_test_add(&session, false, 5, 4, 1, 5, 3, 0)
	defer unit_pkg.destroy(bait)
	tank := melee_test_add(&session, false, 4, 5, 1, 0, 30, 0)
	defer unit_pkg.destroy(tank)

	aggressive_melee_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.action, defs.AI_Action.Attack)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 4, y = 5})
}

@(test)
test_combat_preview_does_not_change_hp :: proc(test: ^testing.T) {
	data.init()
	attacker := data.make_unit(.Hale)
	defer unit_pkg.destroy(attacker)
	defender := data.make_unit(.Hale)
	defer unit_pkg.destroy(defender)
	attacker.attack = 10
	defender.defense = 5
	defender.friendly = false
	attacker_hp := attacker.hp.current
	defender_hp := defender.hp.current

	damage, sure_hit := unit_pkg.combat_preview_attack_damage(attacker, defender)
	testing.expect_value(test, damage, 3)
	testing.expect(test, sure_hit)
	testing.expect_value(test, attacker.hp.current, attacker_hp)
	testing.expect_value(test, defender.hp.current, defender_hp)

	unit_pkg.apply_status(attacker, .Blind)
	damage, sure_hit = unit_pkg.combat_preview_attack_damage(attacker, defender)
	testing.expect_value(test, damage, 1)
	testing.expect(test, !sure_hit)
	testing.expect_value(test, attacker.hp.current, attacker_hp)
	testing.expect_value(test, defender.hp.current, defender_hp)
}

@(private = "file")
melee_test_game :: proc() -> game_pkg.Game {
	data.init()
	session: game_pkg.Game
	game_pkg.game_init(&session, game_pkg.GAME_STUB_WIDTH, game_pkg.GAME_STUB_HEIGHT)
	return session
}

@(private = "file")
melee_test_add :: proc(
	session: ^game_pkg.Game,
	friendly: bool,
	x, y, attack, defense, hp, movement: int,
) -> ^unit_pkg.Unit {
	person := data.make_unit(.Hale)
	person.friendly = friendly
	person.ai_role = .Aggressive_Melee
	person.attack = attack
	person.defense = defense
	person.hp.current = hp
	person.hp.max = max(hp, 1)
	person.movement = movement
	game_pkg.game_add_unit(session, person, x, y)
	return person
}
