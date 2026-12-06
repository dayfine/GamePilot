(** Sword and Shield: call a Flying Taxi from the overworld, from one known
    place to another. The X menu (its cursor on Pokédex, where every SwSh menu
    flow leaves it) opens the Town Map one row down; X on the map puts its
    cursor back on the player, so the cursor starts on the [from] place however
    an earlier use left it. Stick nudges then move the cursor by the offset from
    [from] to [to] on the map, A asks "Would you like to call a Flying Taxi?"
    with Yes first, and A again flies. As FRLG's {!Frlg_actions.Fly_towns} and
    BDSP's {!Bdsp_actions.Fly} step to a destination's place on their maps, this
    holds the stick for the distance between two places' coordinates. New code,
    no fork counterpart.

    Limit: the coordinates are those of the unscrolled map. A move long enough
    to scroll the map would need to be split into segments that each stay on
    screen; no known move does yet. *)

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

type point = { x : int; y : int }
(** A spot on the unscrolled Town Map, in pixels of the native 1920x1080 frame:
    [x] right, [y] down. *)

type place = {
  name : string;  (** As a plan names it (["motostoke"]). *)
  coordinates : point;
}
(** A spot on the Town Map: where the cursor starts in a town, or a taxi point.
*)

val known_places : place list
(** Every place a taxi call can start from or go to. *)

val cursor_px_per_ms : float
(** How far the Town Map's cursor moves per ms of a held stick, in native
    pixels; it starts at once and does not snap while it moves. *)

val nudges_between : point -> point -> nudge list
(** The one straight hold from the first coordinates to the second: heading
    [atan2 dx (-dy)] (0 up the screen, clockwise) and the distance over
    {!cursor_px_per_ms}; none when the two are the same. *)

val nudges : from:string -> destination:string -> (nudge list, string) result
(** {!nudges_between} the two named places; [Error] naming the known places for
    any other name. *)

val run : game_steps -> nudge list -> (unit, Engine_run.Failure.cause) result
(** Opens the Town Map, puts its cursor on the player, nudges it, calls the taxi
    to where it rests and waits for the landing. *)

val nudges_of_args : Json_field.obj -> (nudge list, string) result
(** An event's [from] and [to]: the places' names, as {!known_places} has them.
*)
