(** The live {!Link_trade.game_steps} of one console, and [frlg.link_trade]'s
    run on two consoles: {!Desk_link}, {!Trade_screen_steps} and {!Room_leave}
    over {!Effects}, each slot inside its own session
    ({!Live_run.Multi_console_run.run_phase}) with {!Link_input.probes}. *)

type config = Link_input.config
(** Timings and limits ({!Link_input.config}). *)

val default_config : config
(** {!Link_input.default_config}. *)

val next_cursor_button :
  current:Frlg_readers.Trade_center.cursor ->
  target_slot:int ->
  Wire.button option
(** {!Trade_screen_steps.next_cursor_button}. *)

val role_of_slot : string -> Link_trade.role
(** [Left] for the slot named ["left"], [Right] for any other. *)

val live_game_steps :
  ?config:config -> role:Link_trade.role -> unit -> Link_trade.game_steps
(** One console's steps as [role] (the left console leads the group and walks
    out first). Called inside the slot's {!Effects} session. *)

val run_on_consoles :
  ?config:config ->
  ?timeouts:Link_trade.timeouts ->
  ?lease_interval_s:float ->
  ?report:Trade_report.t ->
  steps:int Live_run.Multi_console_run.runner_steps ->
  Live_run.Multi_console_run.context ->
  Trade_plan.t ->
  (Link_trade.summary, string) result
(** Checks the context holds slots [left] and [right], then runs {!Link_trade}
    on them, each with {!Link_input.probes} subscribed and its steps shown on
    [report]. *)
