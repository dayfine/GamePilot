(** Coordinated 2-console Trade Center state machine for [frlg.link_trade].

    Drives [left] and [right] consoles in lockstep through Cable Club entry,
    Trade Table seating, per-pair offer/confirm/trade-with-asymmetric-evolution
    rounds, exit and the walk out to the 2F using {!Multi_console.run_parallel}
    ([Fail_fast]) and named {!Multi_console.Barrier} rendezvous points. *)

(** Logical role of one console in a 2-console link trade. *)
type role =
  | Left  (** Left console slot (["left"]). *)
  | Right  (** Right console slot (["right"]). *)

type game_steps = {
  enter_desk : unit -> (unit, string) result;
      (** Talk to the 2F Cable Club receptionist and save up to link standby. *)
  seat_at_table : unit -> (unit, string) result;
      (** Walk into the Trade Center and sit at the Trade Table. *)
  select_party_slot : int -> (unit, string) result;
      (** Move cursor to the 1-based party slot and choose TRADE. *)
  confirm_trade : unit -> (unit, string) result;
      (** Confirm the Trade YES/NO prompt. *)
  wait_trade_and_evolution : allow_evolution:bool -> (bool, string) result;
      (** Wait out the trade animation and any evolution prompts until back on
          the Trade Table; returns [true] if an evolution occurred. *)
  exit_trade_table : unit -> (unit, string) result;
      (** Select CANCEL and YES to leave the Trade Table. *)
  leave_trade_center : unit -> (unit, string) result;
      (** Out of the Trade Center to the 2F, once both left the table. *)
  renew_lease : unit -> unit;
      (** Keep the console session lease alive while waiting at a barrier. *)
}
(** Game I/O actions for one console during a link trade. *)

type timeouts = {
  desk_s : float;  (** Timeout for desk and seating barriers. *)
  offer_s : float;  (** Timeout for slot selection and confirmation barriers. *)
  trade_s : float;  (** Timeout for trade animation and evolution barrier. *)
  exit_s : float;  (** Timeout for the final exit barrier. *)
}
(** Per-phase barrier timeouts in seconds. *)

type summary = {
  trades_completed : int;  (** Number of trades completed. *)
  left_evolutions : int;  (** Evolutions observed on the left console. *)
  right_evolutions : int;  (** Evolutions observed on the right console. *)
}
(** Summary of a completed link-trade session. *)

val left_slot : string
(** Canonical slot name for the left console (["left"]). *)

val right_slot : string
(** Canonical slot name for the right console (["right"]). *)

val roles : string list
(** Ordered role names expected by [frlg.link_trade] ([["left"; "right"]]). *)

val default_timeouts : timeouts
(** Production barrier timeouts covering Cable Club entry, offers, evolutions,
    and exit. *)

val run :
  ?parent:Multi_console.Scope.t ->
  ?log:Multi_console.Coord_log.recorder ->
  ?timeouts:timeouts ->
  ?lease_interval_s:float ->
  left:game_steps ->
  right:game_steps ->
  Trade_plan.t ->
  (summary, string) result
(** Runs the full 3-phase link-trade state machine across [left] and [right]
    according to [plan]. Any failure on either console cancels the sibling via
    [Fail_fast] and barrier poisoning. *)

val run_with_runner :
  ?log:Multi_console.Coord_log.recorder ->
  ?timeouts:timeouts ->
  ?lease_interval_s:float ->
  run_parallel:
    ((scope:Multi_console.Scope.t -> slot:string -> (int, string) result) ->
    int Multi_console.slot_result list) ->
  steps_for_slot:(string -> game_steps) ->
  Trade_plan.t ->
  (summary, string) result
(** Runs the link-trade state machine using a caller-provided parallel runner
    (such as {!Multi_console_run.run_phase}) so each slot executes inside its
    own session effect handler. *)
