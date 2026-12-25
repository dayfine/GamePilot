(** FireRed's story {!Pokemon_engine.Game.t}: the plan's events and game actions
    by name, each to its handler (in [overworld/], [battle/] and [rng/], on the
    state they share, {!Checkpoint_state}). Built-in kinds no handler here takes
    fail as [not_implemented]: they come from their own libraries.

    FireRed can't show where the player stands, so the position is reckoned: a
    walk, Fly, lift or ferry ends where it lands, and any other event that
    passes leaves the player on its [declared_after] tile (the fork's
    StoryStepRunner). The party is reckoned too ({!Party_roster}). *)

type config = Checkpoint_state.config = {
  world : Frlg_overworld.Frlg_steps.world;
  gait : Frlg_overworld.Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Runs from a wild battle, back to the overworld. *)
  flags : string -> bool;
  party : Party_roster.t option;
      (** The party at the checkpoint's start; [None]: read from the game before
          the first action that finds a member by its species
          ({!Action_args.picks_member}). *)
  grind_cap : int option;
      (** Testing: every ["grind"] ends, passing, after this many battles
          ({!Grind.run}'s [cap]). *)
  center : Pokemon_engine.Pose.grid option;
      (** The nurse's stand pose to heal at between loop rounds (from the places
          table); [None]: heal fails as [not_implemented]. *)
  reload : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Back to the checkpoint's start state. *)
  program_options : Run_options.t;
      (** The program's options the run was given (gamepilot run --options,
          checked against its registry entry): a game action of the program's
          reads its choices with {!Run_options.find} or {!Run_options.int}. *)
  default_frame_model : string;
      (** Default RNG frame model (["mgba"] or ["switch"]) used by ["wild_rng"],
          ["gift_rng"], and ["static_rng"] when a plan omits ["frame_model"]. *)
  rng_reset_mode : Rng_reset.mode;
      (** How ["wild_rng"], ["gift_rng"], and ["static_rng"] hard-reset between
          attempts ({!Rng_reset.Mgba} on mGBA, {!Rng_reset.Switch} on Switch).
      *)
  console_id : string option;
      (** The console's [consoles.json] id, whose Switch RNG calibration
          ({!Frlg_rng.Switch_rng_calibration}) the RNG actions load and update;
          [None] on mGBA, where an RNG action on the ["switch"] frame model
          fails as [no_console]. *)
  open_stage : string -> (string option, string) result;
      (** The living-dex stage a shiny of this species still fills on the run's
          save, [None] when its line has enough; [Error] when that is not known.
      *)
  log : string -> unit;
}

type t

val create :
  ?events:Pokemon_engine.Plan.event list ->
  ?kept_party:Room_policy.member list ->
  ?unsaved_shiny:Unsaved_shiny.t ->
  config ->
  start:Pokemon_engine.Pose.observed option ->
  t
(** [events]: the checkpoint's, for {!Checkpoint_state.battle_ahead}. [start]:
    where the player stands at its start, if known. [kept_party]: the first
    members there with their moves, for trainer battles until an event may change
    them ({!Trainer_attackers}). [unsaved_shiny]: {!Checkpoint_state.create}. *)

val game : t -> Pokemon_engine.Game.t

val party : t -> Party_roster.t
(** The party as reckoned now. *)
