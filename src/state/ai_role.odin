package state

import "core:log"

import game_pkg "../game"

// true means this role took the turn.
@(private)
ai_role_take_turn :: proc(game: ^game_pkg.Game) -> bool {
	if game == nil {
		log.panic("game is nil.")
	}

	current := game_pkg.game_current_unit(game)
	if current == nil {
		return false
	}

	switch current.ai_role {
	case .None:
		return false
	}

	return false
}
