package game

import "core:testing"

import "../data"
import "../defs"
import unit_pkg "../unit"
import rl "vendor:raylib"

@(private = "file")
camera_test_view :: proc() -> rl.Vector2 {
	return {f32(defs.WINDOW.width), f32(defs.WINDOW.height)}
}

@(private = "file")
camera_test_stub_map :: proc() -> rl.Vector2 {
	return {f32(GAME_STUB_WIDTH * defs.TILE_SIZE), f32(GAME_STUB_HEIGHT * defs.TILE_SIZE)}
}

@(test)
test_camera_inside_dead_zone_stays :: proc(test: ^testing.T) {
	view := camera_test_view()
	map_px := camera_test_stub_map()
	// Tile (4, 4) sits inside the two-tile inset when the camera is at the origin.
	focus := rl.Vector2{f32(4 * defs.TILE_SIZE), f32(4 * defs.TILE_SIZE)}
	got := camera_for_focus({}, focus, map_px, view)
	testing.expect_value(test, got, rl.Vector2{})

	// Already scrolled, and the same block is still inside that camera's inset.
	held := rl.Vector2{40, 20}
	got = camera_for_focus(held, focus, map_px, view)
	testing.expect_value(test, got, held)
}

@(test)
test_camera_past_inset_scrolls :: proc(test: ^testing.T) {
	view := camera_test_view()
	map_px := camera_test_stub_map()
	margin := f32(CAMERA_EDGE_MARGIN * defs.TILE_SIZE)
	tile := f32(defs.TILE_SIZE)

	// Tile 8's right edge passes the inset. Tile row 4 stays inside vertically.
	right := rl.Vector2{f32(8 * defs.TILE_SIZE), f32(4 * defs.TILE_SIZE)}
	got := camera_for_focus({}, right, map_px, view)
	testing.expect_value(test, got.x, right.x + tile - (view.x - margin))
	testing.expect_value(test, got.y, f32(0))

	// Tile row 7's bottom edge passes the inset. Column 4 stays inside horizontally.
	bottom := rl.Vector2{f32(4 * defs.TILE_SIZE), f32(7 * defs.TILE_SIZE)}
	got = camera_for_focus({}, bottom, map_px, view)
	testing.expect_value(test, got.x, f32(0))
	testing.expect_value(test, got.y, bottom.y + tile - (view.y - margin))
}

@(test)
test_camera_map_edges_clamp :: proc(test: ^testing.T) {
	view := camera_test_view()
	map_px := camera_test_stub_map()

	got := camera_for_focus({}, {}, map_px, view)
	testing.expect_value(test, got, rl.Vector2{})

	corner := rl.Vector2 {
		f32((GAME_STUB_WIDTH - 1) * defs.TILE_SIZE),
		f32((GAME_STUB_HEIGHT - 1) * defs.TILE_SIZE),
	}
	got = camera_for_focus({}, corner, map_px, view)
	testing.expect_value(test, got.x, map_px.x - view.x)
	testing.expect_value(test, got.y, map_px.y - view.y)
}

@(test)
test_camera_smaller_than_view_stays :: proc(test: ^testing.T) {
	view := camera_test_view()
	map_px := rl.Vector2{f32(4 * defs.TILE_SIZE), f32(4 * defs.TILE_SIZE)}
	// Past the inset, so an unbounded camera would move. The map cannot.
	focus := rl.Vector2{200, 200}
	got := camera_for_focus({}, focus, map_px, view)
	testing.expect_value(test, got, rl.Vector2{})
}

@(private = "file")
camera_test_unit :: proc(game: ^Game, x, y: int) -> ^unit_pkg.Unit {
	data.init()
	unit := data.make_unit(.Hale)
	if !game_add_unit(game, unit, x, y) {
		unit_pkg.destroy(unit)
		return nil
	}
	return unit
}

@(test)
test_camera_focus_follows_animating_unit :: proc(test: ^testing.T) {
	game := test_game_full()
	defer game_destroy(&game)
	hale := camera_test_unit(&game, 4, 4)
	defer unit_pkg.destroy(hale)

	game_initialize_highlight(&game)
	hale.is_animating = true
	hale.world_position = {100, 96}
	testing.expect(test, !game.highlight.aimed)

	focus, ok := game_camera_focus(&game)
	testing.expect(test, ok)
	testing.expect_value(test, focus, hale.world_position)
}

@(test)
test_camera_focus_follows_aimed_highlight :: proc(test: ^testing.T) {
	game := test_game_full()
	defer game_destroy(&game)
	hale := camera_test_unit(&game, 4, 4)
	defer unit_pkg.destroy(hale)
	judy := data.make_unit(.Judy)
	defer unit_pkg.destroy(judy)
	testing.expect(test, game_add_unit(&game, judy, 8, 4))

	game_initialize_highlight(&game)
	testing.expect(test, !game.highlight.aimed)
	game_set_highlight_target(&game, judy)
	testing.expect(test, game.highlight.aimed)
	game_update_highlight(&game, 1.0 / 60)
	testing.expect(test, !hale.is_animating)

	focus, ok := game_camera_focus(&game)
	testing.expect(test, ok)
	testing.expect_value(test, focus, game.highlight.current_position)
	testing.expect(test, focus != hale.world_position)
}

@(test)
test_camera_focus_follows_still_unit :: proc(test: ^testing.T) {
	game := test_game_full()
	defer game_destroy(&game)
	hale := camera_test_unit(&game, 8, 4)
	defer unit_pkg.destroy(hale)

	game_initialize_highlight(&game)
	game.highlight.current_position = {}
	game.highlight.target_position = {}
	testing.expect(test, !game.highlight.aimed)
	testing.expect(test, !hale.is_animating)

	focus, ok := game_camera_focus(&game)
	testing.expect(test, ok)
	testing.expect_value(test, focus, hale.world_position)

	game_update_camera(&game)
	margin := f32(CAMERA_EDGE_MARGIN * defs.TILE_SIZE)
	tile := f32(defs.TILE_SIZE)
	view_w := f32(defs.WINDOW.width)
	testing.expect_value(test, game.camera.x, hale.world_position.x + tile - (view_w - margin))
	testing.expect_value(test, game.camera.y, f32(0))
}

@(test)
test_camera_focus_without_unit_leaves_camera :: proc(test: ^testing.T) {
	game := test_game_full()
	defer game_destroy(&game)
	game.camera = {10, 12}

	_, ok := game_camera_focus(&game)
	testing.expect(test, !ok)
	game_update_camera(&game)
	testing.expect_value(test, game.camera, rl.Vector2{10, 12})
}
