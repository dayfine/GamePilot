(** Runs one checkpoint of a FireRed plan live: the start state loaded (when
    given), the overworld's probes subscribed, then the plan's events through
    {!Pokemon_engine.Runner} with FireRed's {!Frlg_actions.Checkpoint_game}.
    What [gamepilot run --plan] runs, and replays from its wire log. *)

type options = {
  state : string option;
      (** A save state of the checkpoint's start, loaded first and again on
          reload. *)
  party : Frlg_actions.Party_roster.t option;
      (** The party at the start; [None]: read from the game when an action
          first needs it ({!Frlg_actions.Checkpoint_game.config}). *)
  center : string option;  (** The town whose Center heals between rounds. *)
  grind_cap : int option;
      (** Testing: each grind ends, passing, after this many battles, and its
          goal ([knows], [levels]) is skipped. A capped run's end is not the
          next checkpoint's start. *)
  gait : Frlg_overworld.Route_legs.gait;
  end_check_only : bool;
      (** Run no events, only check the start state against the postconditions:
          a live check that a state holds what a checkpoint promises. Neither
          the end position nor a promise of a change is checked. *)
  program_options : Run_options.t;
      (** The program's options (gamepilot run --options), for its game actions
          ({!Frlg_actions.Checkpoint_game.config}). *)
  default_frame_model : string;
      (** Default RNG frame model (["mgba"] or ["switch"]) when a plan omits
          ["frame_model"]. *)
  rng_reset_mode : Frlg_actions.Rng_reset.mode;
      (** How ["wild_rng"], ["gift_rng"], and ["static_rng"] hard-reset between
          attempts. *)
  console_id : string option;
      (** The console the run drives, whose Switch RNG calibration the RNG
          actions use ({!Frlg_actions.Checkpoint_game.config}). *)
  open_stage : string -> (string option, string) result;
      (** {!Frlg_actions.Checkpoint_game.config}. *)
  log : string -> unit;
}

val maps_dir : string
(** PokemonSimulation's FireRed maps, from the repo root. *)

val load_world : unit -> (Frlg_overworld.Frlg_steps.world, string) result
(** Every runtime map of {!maps_dir}, found from the working directory, with
    each standard Pokemon Center's coded room in place of its map file
    ({!Frlg_overworld.Standard_center.with_rooms}). *)

val load_map : string -> (Grid_maps.Map_data.t, string) result
(** The map of that name as {!load_world} has it: a standard Center's coded
    room, or else its runtime file. *)

val check_plan : Pokemon_engine.Plan.t -> (unit, string) result
(** A FireRed plan whose [execution.menu], when given, is ["full"] (the Start
    menu rows the actions press to), and whose first event, when it starts
    outdoors, is a [fly]: FireRed does not read the map, so only a Fly's landing
    tells it where the player is. *)

val start_of :
  Pokemon_engine.Plan.checkpoint -> Pokemon_engine.Pose.observed option
(** The checkpoint's [start] when it names one tile. *)

val capped_postconditions :
  grind_cap:int option ->
  Pokemon_engine.Plan.t ->
  Pokemon_engine.Postconditions.t * string list
(** The postconditions a run checks, and the ones it skips, one line each
    (["level mr-mime at least 33 (grind capped at 8)"]): with a grind cap, the
    [knows] and [levels] ones a capped grind does not reach; none without. *)

type from_event = {
  range : Engine_run.Event_range.t;
  kept : Pokemon_engine.Saved.t;
      (** What the run that kept the first event's state read at the
          checkpoint's start ({!Pokemon_engine.Event_snapshot}). *)
}
(** A partial run: its events, from a state kept at the first one's start. *)

type keep_event_state =
  index:int -> Pokemon_engine.Plan.event -> Pokemon_engine.Saved.t -> unit
(** Keeps the state at an event's start, with the checkpoint's start reads. *)

val run :
  ?at:Pokemon_engine.Pose.observed ->
  ?assume_start:bool ->
  ?end_at:Pokemon_engine.Pose.grid ->
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  ?on_saved:(Pokemon_engine.Pose.observed option -> unit) ->
  ?on_flag_held:(string -> unit) ->
  ?actions:(string * Pokemon_engine.Game.game_action) list ->
  ?from_event:from_event ->
  ?keep_event_state:keep_event_state ->
  ?kept_party:Room_policy.member list ->
  options ->
  Frlg_overworld.Frlg_steps.world ->
  Pokemon_engine.Plan.t ->
  (Pokemon_engine.Pose.observed option, Pokemon_engine.Failure.t) result
(** Runs and checks the checkpoint (or [from_event]'s events): the reckoned end.
    [at]: the start pose, else the declared one, or with [~assume_start:false]
    unknown (fails if {!Start_check.required}); [end_at]: the end pose;
    [on_saved]: {!Caller_hooks}; [kept_party]: {!Frlg_actions.Checkpoint_game}.
*)

val goal_holds :
  log:(string -> unit) -> id:string -> Pokemon_engine.Postconditions.t -> bool
(** In the effect context, from the overworld and back to it: whether a
    repeating checkpoint's goal ({!Pokemon_engine.Plan.repeat}'s [until]) holds
    now, read as postconditions are ({!Postcondition_reads}). A goal with
    nothing in it, or one not read, does not hold. *)
