(** The mining wall's console, offline: {!Mining_loop.game_steps} over a
    {!Mining_wall.wall}, so {!Mining_loop} plays a wall with the same presses it
    sends the Switch. The simulator keeps its own cursor and tool and moves them
    only by those presses, so a wrong press strikes the wrong tile. A look shows
    the wall's true cells (the reader's view is the console's concern) and a
    dialog once the wall is finished. GamePilot's own, from
    docs/design/Minigame-Loop.md. *)

type t
(** One offline wall and the controls' state. *)

val create : Mining_wall.wall -> t
(** A wall just opened: cursor at {!Mining_minigame.start_cursor}, Pickaxe. *)

val game_steps : t -> Mining_loop.game_steps
(** Looks at, presses on and waits over [t]. The clock moves by the waits. *)

val wall : t -> Mining_wall.wall
(** The wall now. *)

val strikes : t -> (Mining_wall.tool * int * int) list
(** Every strike sent, oldest first: the tool and the tile [(col, row)]. *)

val waits_ms : t -> int list
(** Every wait sent, oldest first. *)
