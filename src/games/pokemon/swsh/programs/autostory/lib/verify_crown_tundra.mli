(** Talk to a train station's staff and use their 3-row destination menu: check
    that Wedgehurst Station offers "Crown Tundra Station", or board the train on
    row 1 at Wedgehurst Station or Crown Tundra Station's ticket gate. *)

type screen = { dialog : Swsh_readers.Dialog_box.t; station_menu : bool }
(** Screen state observed while talking to the station staff. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}
(** Screen reads, input submission, clock and logging for talking to the station
    staff. *)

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
(** [board ~destination steps ~timeout_ms] talks to the station staff until the
    3-row destination menu appears, selects row 1 and presses [A] to board the
    train: "Crown Tundra Station" at Wedgehurst, "Wild Area Station" at Crown
    Tundra Station's ticket gate (the same card: "Wedgehurst Station" / "Wild
    Area Station" / "Quit"). [destination] names row 1 in the log. *)
