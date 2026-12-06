(** Verify or board "Crown Tundra Station" in the Wedgehurst Station attendant's
    destination menu. *)

type screen = { dialog : Swsh_readers.Dialog_box.t; station_menu : bool }
(** Screen state observed during the Wedgehurst Station destination check. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}
(** Screen reads, input submission, clock and logging for the Wedgehurst Station
    attendant interaction. *)

val run :
  game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** [run steps ~timeout_ms] talks to the Wedgehurst Station attendant in front
    of the player, advances his greeting until the 3-row destination menu
    containing "Crown Tundra Station" appears, logs confirmation, cancels the
    menu with [B], and returns [Ok ()] once free overworld control returns. *)

val board :
  destination:string ->
  game_steps ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [board steps ~timeout_ms] talks to the station staff until the 3-row
    destination menu appears, selects row 1 and presses [A] to board the train:
    "Crown Tundra Station" at Wedgehurst, "Wild Area Station" at Crown Tundra
    Station's ticket gate (the same card: "Wedgehurst Station" / "Wild Area
    Station" / "Quit"). [destination] names row 1 in the log. *)
