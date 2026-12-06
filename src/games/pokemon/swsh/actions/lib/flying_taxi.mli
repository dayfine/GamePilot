(** Sword and Shield: call a Flying Taxi from the overworld. The X menu (its
    cursor on Pokédex, where every SwSh menu flow leaves it) opens the Town Map
    one row down, with its cursor on the player's town; stick nudges move the
    cursor, which snaps onto the nearest taxi point, A asks "Would you like to
    call a Flying Taxi?" with Yes first, and A again flies. Played on console B
    (2026-12-06). New code, no fork counterpart. *)

type game_steps = {
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
      (** Open the X menu with its cursor on Pokédex. *)
  press : Wire.button -> int -> unit;
      (** Press a button, then wait that many ms. *)
  nudge : float -> int -> (unit, Engine_run.Failure.cause) result;
      (** Hold the stick toward a heading (degrees, 0 up the screen) for that
          many ms, then let go. *)
  wait_for_landing : unit -> (unit, Engine_run.Failure.cause) result;
      (** Wait out the flight until the overworld shows. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What calling a taxi reads and does in the game. *)

type nudge = { heading : float; hold_ms : int }
(** One stick hold on the Town Map. *)

val run : game_steps -> nudge list -> (unit, Engine_run.Failure.cause) result
(** Opens the Town Map, nudges its cursor, calls the taxi to where it rests and
    waits for the landing. *)

val nudges_to : string -> (nudge list, string) result
(** The Town Map nudges to a named taxi place, from where the cursor starts
    there; [Error] naming the known places for any other name. *)

val nudges_of_args : Json_field.obj -> (nudge list, string) result
(** An event's [to]: the taxi place's name, as {!nudges_to} knows it. *)
