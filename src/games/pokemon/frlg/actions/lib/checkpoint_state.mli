(** What {!Checkpoint_game}'s event handlers share while a checkpoint runs: the
    run's config, the player's reckoned pose and world (trees cut, gates open),
    and the reckoned party ({!Party_reading}). The handlers sit by job in
    [overworld/], [battle/] and [rng/], beside the actions they run. *)

type config = {
  world : Frlg_overworld.Frlg_steps.world;
  gait : Frlg_overworld.Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
  flags : string -> bool;
  party : Party_roster.t option;
  grind_cap : int option;
  center : Pokemon_engine.Pose.grid option;
  reload : unit -> (unit, Pokemon_engine.Failure.cause) result;
  program_options : Run_options.t;
  default_frame_model : string;
  rng_reset_mode : Rng_reset.mode;
  console_id : string option;
  open_stage : string -> (string option, string) result;
  log : string -> unit;
}
(** {!Checkpoint_game.config}, whose fields are documented there. *)

type t = {
  config : config;  (** The run's config, as given to {!create}. *)
  events : Pokemon_engine.Plan.event list;
      (** The checkpoint's events, as given to {!create}. *)
  mutable at : Pokemon_engine.Pose.observed option;
      (** Where the player is reckoned to stand. *)
  mutable world : Frlg_overworld.Frlg_steps.world;
      (** The world as walked now: the config's, with trees cut since. *)
  party : Party_roster.t ref;  (** The party as reckoned now. *)
  reading : Party_reading.t;
      (** Reads the members' summaries when the config states no party. *)
  mutable party_moves : Room_policy.member list option;
      (** The members' moves as last read for a walk's trainer battles
          ({!Trainer_attackers.read}), kept until an event that may change them
          ({!forget_party_moves}). *)
  mutable kept_party : Room_policy.member list;
      (** The first members with their moves as the party stood at the
          checkpoint's start (the console's kept party), while no event since
          may have changed them; [[]] when none was given or one may have. *)
  walked : Frlg_overworld.Walked_trail.t;
      (** The tiles walked since the walks last knew where the player stood
          ({!Frlg_overworld.Route_walk.t}'s [walked]), kept from one walk event
          to the next. *)
  unsaved_shiny : Unsaved_shiny.t;
      (** The shiny caught since the last save in the game. *)
}
(** One checkpoint run's state. *)

val create :
  ?events:Pokemon_engine.Plan.event list ->
  ?kept_party:Room_policy.member list ->
  ?unsaved_shiny:Unsaved_shiny.t ->
  config ->
  start:Pokemon_engine.Pose.observed option ->
  t
(** [events] (for {!battle_ahead}) and [kept_party] (the first members at the
    start, with their moves) are [[]] by default. [start]: where the player
    stands at the checkpoint's start, if known. [unsaved_shiny]: where the hunts
    note a shiny; a new one by default. *)

val party : t -> Party_roster.t
(** The party as reckoned now. *)

val joined_shiny : t -> string -> unit
(** A shiny of this species joined the party; no save covers it yet. *)

val adopt_declared : t -> Pokemon_engine.Plan.event -> unit
(** After an event that passed: its declared pose, when it names one tile. A
    pose with no facing on the tile already reckoned keeps the facing reckoned
    (a Fly's landing faces south). *)

val declared :
  t -> Pokemon_engine.Plan.event -> (unit, 'e) result -> (unit, 'e) result
(** The outcome, the event's declared pose adopted when it passed. *)

val map_now : t -> string option
(** The map the player is reckoned on. *)

val lands :
  t -> Pokemon_engine.Pose.observed -> (unit, 'e) result -> (unit, 'e) result
(** The outcome, the player reckoned at the pose when it passed. *)

val battle_ahead : t -> Pokemon_engine.Plan.event -> bool
(** Whether a later event of the checkpoint is a battle that needs the party's
    moves read before it starts: a plan's battle or a [setup_battle], in either
    arm of a branch too. Walks and grinds read the moves themselves. [true] for
    an event not in [events]. *)

val forget_party_moves : t -> unit
(** After an event that may change the party's order or moves (a swap, a battle,
    a catch, the PC, a taught move, a reload): the next walk that fights
    trainers reads them again, and the kept party is dropped. *)

val changing_party : t -> (unit -> 'a) -> 'a
(** Runs an event that may change the party's order or moves: the moves read for
    walks forgotten before it, the kept party (which the event's own read, made
    before it changes anything, may still use) dropped after it. *)

val walk_delays : t -> Frlg_overworld.Walk_interrupts.delays
(** The run's backend's delays from a step to the interrupt it set off being
    seen: the console's when the run's frame model is the Switch's, else mGBA's.
*)
