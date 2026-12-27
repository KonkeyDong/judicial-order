package game

import "core:log"
import "core:math"

import "../defs"
import unit_pkg "../unit"
import rl "vendor:raylib"

// Tiles kept between the focus block and each edge of the view.
CAMERA_EDGE_MARGIN :: 2

// focus is the top-left of a TILE_SIZE block, in logical pixels.
// The camera moves only enough to put that block back inside the inset.
camera_for_focus :: proc(camera, focus, map_px, view_px: rl.Vector2) -> rl.Vector2 {
	margin := f32(CAMERA_EDGE_MARGIN * defs.TILE_SIZE)
	tile := f32(defs.TILE_SIZE)
	next := camera

	if focus.x < next.x + margin {
		next.x = focus.x - margin
	}
	if focus.x + tile > next.x + view_px.x - margin {
		next.x = focus.x + tile - (view_px.x - margin)
	}

	if focus.y < next.y + margin {
		next.y = focus.y - margin
	}
	if focus.y + tile > next.y + view_px.y - margin {
		next.y = focus.y + tile - (view_px.y - margin)
	}

	next.x = camera_clamp_axis(next.x, map_px.x, view_px.x)
	next.y = camera_clamp_axis(next.y, map_px.y, view_px.y)
	return next
}

@(private = "file")
camera_clamp_axis :: proc(value, map_px, view_px: f32) -> f32 {
	max_value := map_px - view_px
	if max_value < 0 {
		max_value = 0
	}

	return math.clamp(value, 0, max_value)
}

// One focus per frame. An animating unit wins. The highlight wins after it is aimed
// at another unit. Otherwise the current unit, if it is on the map.
game_camera_focus :: proc(game: ^Game) -> (rl.Vector2, bool) {
	if game == nil {
		log.panic("game is nil.")
	}

	unit: ^unit_pkg.Unit
	if len(game.units) > 0 {
		unit = game.units[0]
	}

	on_map := unit != nil && unit.on_map
	if on_map && unit.is_animating {
		return unit.world_position, true
	}
	if game.highlight.aimed {
		return game.highlight.current_position, true
	}
	if on_map {
		return unit.world_position, true
	}
	return {}, false
}

game_update_camera :: proc(game: ^Game) {
	if game == nil {
		log.panic("game is nil.")
	}

	focus, ok := game_camera_focus(game)
	if !ok {
		return
	}

	map_px := rl.Vector2 {
		f32(game.grid.width * defs.TILE_SIZE),
		f32(game.grid.height * defs.TILE_SIZE),
	}
	// Logical view. game.window is the scaled OS size.
	view_px := rl.Vector2{f32(defs.WINDOW.width), f32(defs.WINDOW.height)}
	game.camera = camera_for_focus(game.camera, focus, map_px, view_px)
}
