(** The in-game box screen's cursor moved to a party card or a box slot, one
    press per read ({!Sv_readers.Box_screen.cursor}), staying on the party
    column and the grid: toward a card rows first, toward a slot across first.
    Not a port: the fork's [BoxDetector::move_cursor]
    (PokemonSV/Inference/Boxes/PokemonSV_BoxDetection.cpp) presses several at a
    time and wraps through the header and the bottom buttons; this never leaves
    the places it can read. *)

type place = Sv_readers.Box_screen.place
(** A party card or a box slot. *)

val step : at:place -> target:place -> Wire.button option
(** The press from [at] toward [target]; [None] at the target. *)

type game_steps = {
  read_cursor : unit -> place option;
      (** Where the cursor is; [None] when the box screen or its cursor is not
          read. *)
  press : Wire.button -> unit;  (** One press, its cooldown after. *)
}
(** What moving the cursor reads and does in the game. *)

val max_presses : int
(** Presses before giving up: 30. *)

val move : game_steps -> place -> (unit, string) result
(** The cursor moved to the place from wherever it is. [Error] when the cursor
    is not read or the place not reached in {!max_presses}. *)
