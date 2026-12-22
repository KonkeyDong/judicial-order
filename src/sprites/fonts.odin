package sprites

import "core:log"
import "core:strings"

import "../defs"
import rl "vendor:raylib"

menu_font: rl.Font

menu_font_load :: proc() {
	cpath := strings.clone_to_cstring(defs.FONTS.menu, context.temp_allocator)
	menu_font = rl.LoadFont(cpath)
	if menu_font.texture.id == 0 {
		log.panicf("Failed to load menu font: %s", defs.FONTS.menu)
	}

	// Nearest filtering keeps menu text crisp at the game's pixel scale.
	rl.SetTextureFilter(menu_font.texture, .POINT)
	rl.GuiSetFont(menu_font)
}

menu_font_unload :: proc() {
	if menu_font.texture.id == 0 {
		return
	}

	rl.UnloadFont(menu_font)
	menu_font = {}
}
