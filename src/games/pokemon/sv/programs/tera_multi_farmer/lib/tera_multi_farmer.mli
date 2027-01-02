(** Coordinated 2 to 4 console state machine for [sv.tera_multi_farmer].

    Ported from [PokemonSV_TeraMultiFarmer.cpp] in the fork; all console I/O is
    abstracted behind {!host_game_steps} and {!joiner_game_steps} so the
    coordination flow runs over {!Multi_console} primitives with no live readers
    required. *)

(** Result of one console's Tera Raid battle. *)
type battle_outcome =
  | Won  (** The raid boss was defeated. *)
  | Lost  (** The raid timed out or the party was knocked out. *)

(** Action chosen for a single Tera Raid battle turn. *)
type battle_action =
  | Attack of int  (** Use the 1-based move slot without Terastallizing. *)
  | Cheer  (** Use a raid cheer for the turn. *)
  | Terastallize of int  (** Terastallize and use the 1-based move slot. *)

(** What the raid battle screen reports at the start of a turn. *)
type battle_turn_state =
  | Ongoing of {
      tera_ready : bool;  (** [true] when the Tera Orb is charged. *)
    }  (** The battle is waiting for this console's next command. *)
  | Finished of battle_outcome  (** The battle has ended with this outcome. *)

type host_game_steps = {
  open_den_and_read_code : unit -> (string, string) result;
      (** Opens the den as a group and reads the 4- or 6-char raid link code. *)
  start_raid : unit -> (unit, string) result;
      (** Readies up and starts the raid once all joiners are in the lobby. *)
  read_battle_turn : unit -> (battle_turn_state, string) result;
      (** Reads the current raid battle turn state. *)
  perform_battle_action : battle_action -> (unit, string) result;
      (** Executes one raid battle turn action. *)
  finish_post_battle :
    outcome:battle_outcome ->
    reset:bool ->
    catch:bool ->
    ball:string ->
    (unit, string) result;
      (** Resets and reloads at the den when [reset] is true, or finishes
          post-battle rewards and returns to the den. *)
}
(** Game I/O callbacks for the Host console. *)

type joiner_game_steps = {
  open_portal_and_join : code:string -> (unit, string) result;
      (** Opens Poke Portal, enters [code], and joins the raid lobby. *)
  ready_up : unit -> (unit, string) result;
      (** Readies up in the raid lobby for the battle to begin. *)
  read_battle_turn : unit -> (battle_turn_state, string) result;
      (** Reads the current raid battle turn state. *)
  perform_battle_action : battle_action -> (unit, string) result;
      (** Executes one raid battle turn action. *)
  finish_post_battle :
    outcome:battle_outcome -> catch:bool -> ball:string -> (unit, string) result;
      (** Catches with [ball] or skips on a win and returns to the overworld. *)
}
(** Game I/O callbacks for a Joiner console. *)

type joiner = {
  slot : string;  (** Slot identifier, e.g. ["joiner_1"]. *)
  config : Tera_config.t;  (** Effective config for this joiner slot. *)
  steps : joiner_game_steps;  (** Game I/O callbacks for this joiner. *)
}
(** One Joiner console participating in the multi-farming run. *)

type round_summary = {
  round : int;  (** 1-based round index. *)
  link_code : string;  (** Link code published by the host for this round. *)
  host_outcome : battle_outcome;  (** Battle outcome on the host console. *)
  joiner_outcomes : (string * battle_outcome) list;
      (** Battle outcome per joiner slot, in joiner order. *)
}
(** Outcome of a single completed Tera Raid round. *)

type summary = {
  rounds_completed : int;  (** Total number of completed rounds. *)
  wins : int;  (** Rounds where the host recorded {!Won}. *)
  losses : int;  (** Rounds where the host recorded {!Lost}. *)
  rounds : round_summary list;  (** Completed rounds in chronological order. *)
}
(** Aggregate outcome of a {!run} invocation. *)

val run_raid_battle :
  scope:Multi_console.Scope.t ->
  config:Tera_config.t ->
  read_turn:(unit -> (battle_turn_state, string) result) ->
  act:(battle_action -> (unit, string) result) ->
  (battle_outcome, string) result
(** Runs one console's turn-by-turn raid battle loop until {!Finished},
    honouring {!Tera_config.t.cheer_turn}, Terastallization, and cancellation.
*)

val run :
  ?parent:Multi_console.Scope.t ->
  ?log:Multi_console.Coord_log.recorder ->
  ?phase_timeout_s:float ->
  ?renew_lease:(slot:string -> unit) ->
  ?host_slot:string ->
  host_config:Tera_config.t ->
  host_steps:host_game_steps ->
  joiners:joiner list ->
  unit ->
  (summary, string) result
(** Runs the coordinated 2 to 4 console Tera Raid farming loop across [host] and
    1 to 3 [joiners], failing fast on any slot error. *)
