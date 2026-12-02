(** Verify that "Crown Tundra Station" is unlocked in the Wedgehurst Station
    attendant's destination menu, then cancel back to the overworld. *)

type screen = {
  main_menu : bool;
  dialog : Swsh_readers.Dialog_box.t;
  station_menu : bool;
}
(** Screen state observed during the Wedgehurst Station destination check. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}
(** Screen and controller callbacks for the Crown Tundra unlock check. *)

val run :
  game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** [run steps ~timeout_ms] talks to the Wedgehurst Station attendant in front
    of the player, advances his greeting until the 3-row destination menu
    containing "Crown Tundra Station" appears, logs confirmation, cancels the
    menu with [B], and returns [Ok ()] once free overworld control returns. *)

val board :
  game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** [board steps ~timeout_ms] talks to the Wedgehurst Station attendant until
    the 3-row destination menu appears, selects "Crown Tundra Station" (row 1),
    and presses [A] to board the train. *)
