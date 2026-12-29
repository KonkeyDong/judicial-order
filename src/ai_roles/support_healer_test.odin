package ai_roles

import "core:testing"

import "../data"
import "../defs"
import game_pkg "../game"
import unit_pkg "../unit"

@(test)
test_support_healer_skips_above_percent :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	max_hp := 20
	exact := (max_hp * SUPPORT_HEALER_HP_PERCENT) / 100
	caster := healer_test_add(&session, true, 4, 4, 5, max_hp, max_hp, 1, 10)
	defer unit_pkg.destroy(caster)
	hurt := healer_test_add(&session, true, 5, 4, 5, exact / 2, max_hp, 0, 0)
	defer unit_pkg.destroy(hurt)
	healthy := healer_test_add(&session, true, 4, 5, 5, exact + 1, max_hp, 0, 0)
	defer unit_pkg.destroy(healthy)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = hurt.grid_x, y = hurt.grid_y})
	testing.expect_value(test, plan.destination, plan.source)
	healer_expect_unchanged(test, caster, max_hp, 10)
	healer_expect_unchanged(test, hurt, exact / 2, 0)
}

@(test)
test_support_healer_includes_exact_percent :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	max_hp := 20
	exact := (max_hp * SUPPORT_HEALER_HP_PERCENT) / 100
	testing.expect_value(test, exact * 100, max_hp * SUPPORT_HEALER_HP_PERCENT)
	caster := healer_test_add(&session, true, 4, 4, 5, max_hp, max_hp, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, exact, max_hp, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
	healer_expect_unchanged(test, ally, exact, 0)
}

@(test)
test_support_healer_lower_hp_first :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	lower := healer_test_add(&session, true, 5, 4, 5, 4, 20, 0, 0)
	defer unit_pkg.destroy(lower)
	higher := healer_test_add(&session, true, 3, 4, 5, 8, 20, 0, 0)
	defer unit_pkg.destroy(higher)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
	healer_expect_unchanged(test, lower, 4, 0)
	healer_expect_unchanged(test, higher, 8, 0)
}

@(test)
test_support_healer_lower_defense_on_tie :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	soft := healer_test_add(&session, true, 5, 4, 2, 6, 20, 0, 0)
	defer unit_pkg.destroy(soft)
	hard := healer_test_add(&session, true, 3, 4, 9, 6, 20, 0, 0)
	defer unit_pkg.destroy(hard)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_support_healer_larger_missing_on_tie :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	wider := healer_test_add(&session, true, 5, 4, 4, 6, 30, 0, 0)
	defer unit_pkg.destroy(wider)
	narrow := healer_test_add(&session, true, 3, 4, 4, 6, 10, 0, 0)
	defer unit_pkg.destroy(narrow)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_support_healer_prefers_smaller_covering_spell :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 20)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 12, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Heal3)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, plan.destination, plan.source)
	healer_expect_unchanged(test, caster, 20, 20)
	healer_expect_unchanged(test, ally, 12, 0)
}

@(test)
test_support_healer_uses_larger_spell_when_needed :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 40, 40, 0, 20)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 40, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Heal3)

	support_healer_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.spell, defs.Magic_Name.Heal3)
}

@(test)
test_support_healer_skips_unaffordable_spell :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 5)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 12, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Heal3)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
	healer_expect_unchanged(test, caster, 20, 5)
}

@(test)
test_support_healer_uses_spell_that_reaches :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 20)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 7, 4, 5, 12, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Heal3)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal3)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 4, y = 4})
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 7, y = 4})
}

@(test)
test_support_healer_item_beats_costly_spell :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 20)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 12, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	testing.expect(test, unit_pkg.add_item(caster, .Hotdog))

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Use_Item)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.item_slot, 0)
	testing.expect_value(test, plan.destination, plan.source)
	healer_expect_unchanged(test, ally, 12, 0)
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.Hotdog)
}

@(test)
test_support_healer_spell_beats_short_item :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 20)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 9, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)
	testing.expect(test, unit_pkg.add_item(caster, .Hotdog))

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
}

@(test)
test_support_healer_patrols_behind_friendlies :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 1, 0)
	defer unit_pkg.destroy(caster)
	front := healer_test_add(&session, true, 6, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(front)
	enemy := healer_test_add(&session, false, 8, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(enemy)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, plan.destination, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_support_healer_heals_self :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 10, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
	testing.expect_value(test, plan.target, plan.source)
	testing.expect_value(test, plan.destination, plan.source)
	healer_expect_unchanged(test, caster, 10, 10)
}

@(test)
test_support_healer_stays_when_out_of_range :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 8, 4, 5, 5, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.learn_spell(caster, .Heal1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect_value(test, plan.target, game_pkg.AI_PLAN_COORD_INVALID)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	healer_expect_unchanged(test, ally, 5, 0)
}

@(test)
test_support_healer_cures_blind_with_detox :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Blind)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Remove_Status)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Detox1)
	testing.expect_value(test, plan.item_slot, -1)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect(test, unit_pkg.has_status(ally, .Blind))
	healer_expect_unchanged(test, caster, 20, 10)
}

@(test)
test_support_healer_heal_before_cure :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 12, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Blind)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Heal)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Heal1)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_support_healer_antidote_for_poison :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Poison)
	unit_pkg.learn_spell(caster, .Detox1)
	testing.expect(test, unit_pkg.add_item(caster, .Antidote))

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Use_Item)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect_value(test, plan.item_slot, 0)
	testing.expect_value(test, plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.Antidote)
	testing.expect(test, unit_pkg.has_status(ally, .Poison))
}

@(test)
test_support_healer_detox_clears_more_than_antidote :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Poison)
	unit_pkg.apply_status(ally, .Blind)
	unit_pkg.learn_spell(caster, .Detox1)
	testing.expect(test, unit_pkg.add_item(caster, .Antidote))

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Remove_Status)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Detox1)
	testing.expect_value(test, plan.item_slot, -1)
}

@(test)
test_support_healer_ignores_buff :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Shield)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect(test, unit_pkg.has_status(ally, .Shield))
}

@(test)
test_support_healer_antidote_skips_blind :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Blind)
	testing.expect(test, unit_pkg.add_item(caster, .Antidote))

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect(test, unit_pkg.has_status(ally, .Blind))
	testing.expect_value(test, unit_pkg.item_at(caster, 0).name, defs.Item_Name.Antidote)
}

@(test)
test_support_healer_cure_lower_coord :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	east := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(east)
	south := healer_test_add(&session, true, 4, 5, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(south)
	unit_pkg.apply_status(east, .Slow)
	unit_pkg.apply_status(south, .Blind)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	testing.expect_value(test, session.contexts.ai_plan.target, game_pkg.Grid_Coord{x = 5, y = 4})
}

@(test)
test_support_healer_hurt_ally_blocks_cure :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	hurt := healer_test_add(&session, true, 8, 4, 5, 5, 20, 0, 0)
	defer unit_pkg.destroy(hurt)
	blind := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(blind)
	unit_pkg.apply_status(blind, .Blind)
	unit_pkg.learn_spell(caster, .Heal1)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.destination, plan.source)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect(test, unit_pkg.has_status(blind, .Blind))
	healer_expect_unchanged(test, hurt, 5, 0)
}

@(test)
test_support_healer_cures_own_slow :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 10)
	defer unit_pkg.destroy(caster)
	unit_pkg.apply_status(caster, .Slow)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Remove_Status)
	testing.expect_value(test, plan.spell, defs.Magic_Name.Detox1)
	testing.expect_value(test, plan.target, plan.source)
	testing.expect(test, unit_pkg.has_status(caster, .Slow))
}

@(test)
test_support_healer_skips_unaffordable_detox :: proc(test: ^testing.T) {
	session := healer_test_game()
	defer game_pkg.game_destroy(&session)
	caster := healer_test_add(&session, true, 4, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(caster)
	ally := healer_test_add(&session, true, 5, 4, 5, 20, 20, 0, 0)
	defer unit_pkg.destroy(ally)
	unit_pkg.apply_status(ally, .Muddle)
	unit_pkg.learn_spell(caster, .Detox1)

	support_healer_take_turn(&session)
	plan := session.contexts.ai_plan
	testing.expect_value(test, plan.action, defs.AI_Action.Stay)
	testing.expect_value(test, plan.spell, defs.Magic_Name.NoSpell)
	testing.expect(test, unit_pkg.has_status(ally, .Muddle))
	healer_expect_unchanged(test, caster, 20, 0)
}

@(private = "file")
healer_expect_unchanged :: proc(test: ^testing.T, unit: ^unit_pkg.Unit, hp, mp: int) {
	testing.expect_value(test, unit.hp.current, hp)
	testing.expect_value(test, unit.mp.current, mp)
}

@(private = "file")
healer_test_game :: proc() -> game_pkg.Game {
	data.init()
	session: game_pkg.Game
	game_pkg.game_init(&session, game_pkg.GAME_STUB_WIDTH, game_pkg.GAME_STUB_HEIGHT)
	return session
}

@(private = "file")
healer_test_add :: proc(
	session: ^game_pkg.Game,
	friendly: bool,
	x, y, defense, hp, max_hp, movement, mp: int,
) -> ^unit_pkg.Unit {
	person := data.make_unit(.Hale)
	person.friendly = friendly
	if len(session.units) == 0 {
		person.ai_role = .Support_Healer
	}

	person.defense = defense
	person.hp.current = hp
	person.hp.max = max_hp
	person.movement = movement
	person.mp.current = mp
	person.mp.max = max(mp, 1)
	game_pkg.game_add_unit(session, person, x, y)
	return person
}
