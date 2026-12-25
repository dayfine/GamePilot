(** Shuts Cinnabar Lab's fossil doctor in before the gift RNG's save: he wanders
    a tile round his desk (12, 3), and one gone from the player's side by the
    talk costs the try. At (11, 2) he has no free tile while the player stands
    at (11, 3), and the save keeps him there. The player waits at (11, 4), walks
    north, and tells his tile by the step he blocks. GamePilot's own. *)

type game_steps = {
  step : Grid_geometry.Direction.t -> bool option;
      (** Turned that way, one step: whether the player moved, [None] when the
          screen did not tell. *)
  wait : unit -> unit;  (** A moment for him to walk. *)
}
(** What the hold reads and does in the game. *)

val max_steps : int
(** Steps before the hold gives up: 80. *)

val hold : game_steps -> bool
(** From (11, 3): [true] at (11, 3) facing north with him at (11, 2); [false]
    after {!max_steps}, or when a step did not read. *)
