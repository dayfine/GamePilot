(** A Safari Zone wild catch with no RNG ([--options shiny=false]): from the
    save in the gate, the attendant's dialog and the planned walk to the area's
    grass ({!Safari_zone_presses}), then wild battles found by pacing in the
    grass, each of another species fled, the plan's species caught with the
    Safari turns ({!Wild_encounter_method.safari_catch}). GamePilot's own: the
    fork's Safari Zone targets are RNG only. *)

(** How one battle's Safari turns ended. *)
type catch_end =
  | Caught  (** The catch's first message shows. *)
  | Got_away  (** The foe fled, or the turns ran out: look for another. *)
  | Catch_failed of string  (** A step failed: why. *)

type game_steps = {
  enter_zone : unit -> unit;
      (** From the save in the gate: the dialog, the warp in, the walk. *)
  find_encounter : unit -> bool;
      (** Paces in the grass until a wild battle starts; false if none did. *)
  read_species : unit -> string option;
      (** The foe's species, from the battle's opening line. *)
  flee : unit -> bool;  (** RUN until the overworld is back. *)
  catch : unit -> catch_end;  (** The Safari turns, to the battle's end. *)
  finish_catch : unit -> bool;
      (** From the catch's first message back to the overworld. *)
  log : string -> unit;
}
(** What the catch reads and does in the game. *)

(** How the catch ended. *)
type end_ =
  | All_caught  (** The species is caught, back on the overworld. *)
  | No_encounter  (** No battle started: the Safari time or balls ran out. *)
  | Out_of_encounters  (** The plan's battles all started, none caught. *)
  | Failed of string  (** A step failed: why. *)

type result = { end_ : end_; encounters : int }
(** The end, and how many battles started. *)

val run : game_steps -> species:string -> max_encounters:int -> result
(** Enters the zone, then battles until the species is caught or
    [max_encounters] battles have started. *)

val end_name : end_ -> string
(** ["all_caught"], ["no_encounter"], ["out_of_encounters"] or ["failed"]. *)

val pace : Frlg_rng.Safari_zone_route.area -> Grid_geometry.Direction.t
(** The way to pace from the area's grass tile: onto grass and back. *)

val area_game_steps :
  log:(string -> unit) ->
  destination:Capture.destination ->
  Safari_zone_presses.t ->
  Capture_plan.t ->
  policy:Pokemon_catch.Catch_state.policy ->
  config:Battle_catch_steps.config ->
  game_steps
(** The real steps: the presses submitted, {!Capture_steps}' pacing, reading,
    fleeing and finishing, and {!Battle_catch_steps}' Safari turns. *)
