(** Sword and Shield: Box 1 through the X menu's Pokémon screen and its Box Link
    (R), shared by {!Box_deposit} and {!Box_withdraw}. The box opens with the
    red cursor on Box 1's top-left slot; A on a Pokémon opens its menu, whose
    first item is Move; A picks it up and A drops it. Learned on console B
    (2026-12-05). The X menu's cursor must be on Pokédex, where every other SwSh
    menu flow leaves it. *)

type move = { button : Wire.button; release_ms : int }
(** One press: the button, then how long to wait after its release. *)

type timing = {
  nav_ms : int;  (** After a cursor move. *)
  menu_ms : int;  (** After A opens a Pokémon's menu. *)
  pick_ms : int;  (** After A on Move picks it up. *)
  drop_ms : int;  (** After A drops it. *)
}
(** The waits inside the box screen. *)

val timing : timing
(** Console B's waits. *)

val rows : int
(** Box 1's rows: 5. *)

val columns : int
(** Box 1's columns: 6. *)

val step : Wire.button -> int -> move
(** A press and its wait. *)

val navigate : int -> Wire.button -> move list
(** [n] presses of a cursor button, each followed by [timing.nav_ms]. *)

val pick_up : move list
(** A for the Pokémon's menu, A on Move. *)

val drop : move
(** A to drop the Pokémon carried. *)

val run :
  Menu_control.game_steps ->
  move list ->
  done_line:string ->
  (unit, Engine_run.Failure.cause) result
(** Opens the X menu, the Pokémon screen and the box, presses the moves, logs
    [done_line], then backs out to the overworld with the X menu's cursor on
    Pokédex again. [Error] (cause [box_not_closed]) when B does not bring the X
    menu back. *)
