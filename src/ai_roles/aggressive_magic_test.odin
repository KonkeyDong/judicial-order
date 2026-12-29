package ai_roles

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_aggressive_magic_casts_blaze_in_place :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 20, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Magic)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze1)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, plan.source, game_pkg.Grid_Coord{x = 4, y = 4})
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
	magic_expect_unchanged(test, caster, 20, 10)
	magic_expect_unchanged(test, enemy, 20, 0)
}

@(test)
test_aggressive_magic_stands_at_max_range :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 7, 4, 20, 10, 2)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 8, 4, 20, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Magic)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze1)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 7, y = 3})
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 8, y = 4})
}

@(test)
test_aggressive_magic_retreats_from_danger :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 6, 4, 20, 10, 1)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 10, 4, 20, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, plan.target, game_pkg.AI_PLAN_COORD_INVALID)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 6, y = 3})
}

@(test)
test_aggressive_magic_keeps_a_safe_tile :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 5, 4, 20, 10, 2)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 7, 4, 7, 0, 0)
	defer unit_pkg.destroy(enemy)
	lurker := magic_test_add(&session, false, 5, 3, 20, 0, 0)
	defer unit_pkg.destroy(lurker)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Magic)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 6, y = 5})
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 7, y = 4})
}

@(test)
test_aggressive_magic_stands_behind_a_friendly :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 5, 3, 20, 10, 4)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 6, 4, 30, 0, 0)
	defer unit_pkg.destroy(enemy)
	friend := magic_test_add(&session, true, 6, 5, 20, 0, 0)
	defer unit_pkg.destroy(friend)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Magic)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 5, y = 5})
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 6, y = 4})
}

@(test)
test_aggressive_magic_lower_spell_that_kills :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 6, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Blaze4)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze1)
	magic_expect_unchanged(test, enemy, 6, 0)
}

@(test)
test_aggressive_magic_steps_up_to_a_kill :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 10, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Blaze3)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze3)
}

@(test)
test_aggressive_magic_single_spell_when_area_cannot_kill :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 100, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Blaze3)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze1)
}

@(test)
test_aggressive_magic_area_sums_every_enemy :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	near := magic_test_add(&session, false, 5, 4, 100, 0, 0)
	defer unit_pkg.destroy(near)
	far := magic_test_add(&session, false, 6, 4, 100, 0, 0)
	defer unit_pkg.destroy(far)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Bolt1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Bolt1)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_magic_area_kills_a_lone_monster :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 10, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Bolt1)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Bolt1)
}

@(test)
test_aggressive_magic_area_chip_on_one_monster_stays :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 100, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Bolt1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.destination, plan.source)
}

@(test)
test_aggressive_magic_single_target_prefers_cheaper_kill :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 6, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Bolt1)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze1)
}

@(test)
test_aggressive_magic_area_kills_over_one_big_hit :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	near := magic_test_add(&session, false, 5, 4, 5, 0, 0)
	defer unit_pkg.destroy(near)
	far := magic_test_add(&session, false, 6, 4, 5, 0, 0)
	defer unit_pkg.destroy(far)
	unit_pkg.learn_spell(caster, .Bolt1)
	unit_pkg.learn_spell(caster, .Blaze4)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Bolt1)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_magic_one_kill_over_chip_damage :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	near := magic_test_add(&session, false, 5, 4, 20, 0, 0)
	defer unit_pkg.destroy(near)
	far := magic_test_add(&session, false, 6, 4, 20, 0, 0)
	defer unit_pkg.destroy(far)
	unit_pkg.learn_spell(caster, .Bolt1)
	unit_pkg.learn_spell(caster, .Blaze4)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze4)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_magic_skips_unaffordable_spell :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 5, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 10, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Blaze3)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze1)
	magic_expect_unchanged(test, caster, 20, 5)
}

@(test)
test_aggressive_magic_ignores_heal :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 8, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Heal1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.destination, plan.source)
}

@(test)
test_aggressive_magic_skips_shield :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 8, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.apply_status(enemy, .Shield)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	magic_expect_unchanged(test, enemy, 8, 0)
}

@(test)
test_aggressive_magic_desoul_when_damage_cannot_kill :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 100, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Desoul1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Desoul1)
	testing.expect_value(test, plan.item_slot, -1)
	magic_expect_unchanged(test, enemy, 100, 0)
}

@(test)
test_aggressive_magic_damage_over_desoul_when_both_kill :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	enemy := magic_test_add(&session, false, 5, 4, 6, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)
	unit_pkg.learn_spell(caster, .Desoul1)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Blaze1)
}

@(test)
test_aggressive_magic_uses_damage_spell_item :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 0, 0)
	defer unit_pkg.destroy(caster)
	caster.job = {.Gladiator}
	enemy := magic_test_add(&session, false, 5, 4, 6, 0, 0)
	defer unit_pkg.destroy(enemy)
	testing.expect(test, unit_pkg.add_item(caster, .HouseGavel))
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Magic)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze2)
	testing.expect_value(test, plan.item_slot, 0)
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.HouseGavel)
	magic_expect_unchanged(test, caster, 20, 0)
}

@(test)
test_aggressive_magic_area_item_hits_the_group :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 0, 0)
	defer unit_pkg.destroy(caster)
	caster.job = {.Gladiator}
	near := magic_test_add(&session, false, 5, 4, 20, 0, 0)
	defer unit_pkg.destroy(near)
	far := magic_test_add(&session, false, 6, 4, 20, 0, 0)
	defer unit_pkg.destroy(far)
	testing.expect(test, unit_pkg.add_item(caster, .HouseGavel))

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze2)
	testing.expect_value(test, plan.item_slot, 0)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_magic_area_item_chip_on_one_monster_stays :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 0, 0)
	defer unit_pkg.destroy(caster)
	caster.job = {.Gladiator}
	enemy := magic_test_add(&session, false, 5, 4, 100, 0, 0)
	defer unit_pkg.destroy(enemy)
	testing.expect(test, unit_pkg.add_item(caster, .HouseGavel))

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.HouseGavel)
}

@(test)
test_aggressive_magic_skips_smoking_item :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	caster.job = {.Gladiator}
	enemy := magic_test_add(&session, false, 5, 4, 6, 0, 0)
	defer unit_pkg.destroy(enemy)
	testing.expect(test, unit_pkg.add_item(caster, .HouseGavel, damaged = true))
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Blaze1)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).damaged, true)
}

@(test)
test_aggressive_magic_skips_desoul_item :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 20, 0)
	defer unit_pkg.destroy(caster)
	caster.job = {.Hero}
	enemy := magic_test_add(&session, false, 5, 4, 1, 0, 0)
	defer unit_pkg.destroy(enemy)
	testing.expect(test, unit_pkg.add_item(caster, .BriefcaseOfJustice))

	aggressive_magic_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.BriefcaseOfJustice)
	magic_expect_unchanged(test, enemy, 1, 0)
}

@(test)
test_aggressive_magic_ally_is_not_the_target :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	ally := magic_test_add(&session, true, 4, 5, 8, 0, 0)
	defer unit_pkg.destroy(ally)
	enemy := magic_test_add(&session, false, 5, 4, 8, 0, 0)
	defer unit_pkg.destroy(enemy)
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_aggressive_magic_prefers_main_character :: proc(test: ^testing.T) {
	session := magic_test_game()
	defer game_pkg.game_destroy(&session)
	caster := magic_test_add(&session, true, 4, 4, 20, 10, 0)
	defer unit_pkg.destroy(caster)
	mook := magic_test_add(&session, false, 5, 4, 30, 0, 0)
	defer unit_pkg.destroy(mook)
	lead := magic_test_add(&session, false, 4, 5, 30, 0, 0)
	defer unit_pkg.destroy(lead)
	lead.main_character = true
	unit_pkg.learn_spell(caster, .Blaze1)

	aggressive_magic_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 4, y = 5})
}

@(private = "file")
magic_expect_unchanged :: proc(test: ^testing.T, unit: ^unit_pkg.Unit, hp, mp: int) {
	testing.expect_value(test, unit.hp.current, hp)
	testing.expect_value(test, unit.mp.current, mp)
}

@(private = "file")
magic_test_game :: proc() -> game_pkg.Game {
	data.init()
	session: game_pkg.Game
	game_pkg.game_init(&session, game_pkg.GAME_STUB_WIDTH, game_pkg.GAME_STUB_HEIGHT)
	return session
}

@(private = "file")
magic_test_add :: proc(
	session: ^game_pkg.Game,
	friendly: bool,
	x, y, hp, mp, movement: int,
) -> ^unit_pkg.Unit {
	person := data.make_unit(.Hale)
	person.friendly = friendly
	if len(session.units) == 0 {
		person.ai_role = .Aggressive_Magic
	}

	person.hp.current = hp
	person.hp.max = hp
	person.mp.current = mp
	person.mp.max = max(mp, 1)
	person.movement = movement
	game_pkg.game_add_unit(session, person, x, y)
	return person
}
