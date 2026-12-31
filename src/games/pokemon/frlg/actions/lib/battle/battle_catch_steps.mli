(** FireRed/LeafGreen battle adapter for {!Pokemon_catch.Catch_runner}, over
    {!Pokemon_battle.Battle.game_steps} and {!Frlg_readers.Battle_hud}.
    GamePilot's own module (not in the fork).

    It runs only when told ({!Pokemon_catch.Catch_state.Run_away}), answers YES
    to "Use next POKéMON?", and pauses on a level-up, move to learn, evolution
    or timeout. A ball counts as a catch only on the nickname question
    ({!Battle_catch_end}). Its policies are {!Catch_policies}. *)

type config = {
  initial_active_slot : int;
      (** 1-based party slot sent out at the start of the battle. *)
  ball : Battle_ball.choice;
      (** How each throw finds its ball; not read in the Safari Zone. *)
  medicines : string list;
      (** The policy's medicines, status cures and revives by slug, used by name
          ({!Battle_medicine}); each counts as held until its first use reads
          the count. *)
  event_timeout_ms : int;
      (** Maximum time in ms to wait for the next FRLG battle event. *)
  safari_species : string option;
      (** In the Safari Zone, the species whose turn table each throw follows
          ({!Safari_turns}); [None] elsewhere. *)
}
(** Configuration for {!make}. *)

val default_event_timeout_ms : int
(** Default timeout in ms when waiting for the next battle event (30000 ms). *)

val default_config : config
(** Default party slot, the ball the policy names, no medicines, and battle
    event timeout. *)

val config_for : Pokemon_catch.Catch_state.policy -> config
(** {!default_config} with the policy's [medicines], [status_cures] and
    [revives], each name once. *)

val with_probes : ?foe_flight:Foe_flight.t -> (unit -> 'a) -> 'a
(** Run with the battle screen, HUD and optional {!Foe_flight} probes
    subscribed. *)

val make :
  ?battle:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  ?throw_ball:
    (Battle_ball.choice ->
    string ->
    (Battle_ball.outcome, Pokemon_engine.Failure.cause) result) ->
  ?use_medicine:
    (string -> (Battle_medicine.outcome, Pokemon_engine.Failure.cause) result) ->
  ?use_revive:
    (row:int ->
    string ->
    (Battle_medicine.outcome, Pokemon_engine.Failure.cause) result) ->
  ?catch_end:(balls_thrown:int -> Pokemon_catch.Catch_runner.event) ->
  ?foe_flight:Foe_flight.t ->
  ?log:(string -> unit) ->
  config ->
  Pokemon_catch.Catch_runner.game_steps
(** Build FRLG {!Pokemon_catch.Catch_runner.game_steps}, to run inside
    {!with_probes}, on {!Frlg_battle.Battle_steps} (frames to [foe_flight]),
    {!Battle_ball} and {!Battle_medicine} ([use_revive]: party-list row). After
    a ball, battle end or Yes/No goes to [catch_end], not the end alone. *)
