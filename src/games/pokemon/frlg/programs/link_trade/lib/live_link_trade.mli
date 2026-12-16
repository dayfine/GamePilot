(** Live Cable Club and Trade Center {!Link_trade.game_steps} builder and
    multi-console runner for [frlg.link_trade].

    Drives one console over {!Effects} using {!Frlg_readers.Trade_center} screen
    classifications and bridges {!Link_trade} onto
    {!Live_run.Multi_console_run.run_phase} with lease renewal and probe
    scoping. *)

type config = {
  button_hold_ms : int;  (** Duration a menu or dialog button is held. *)
  tap_cooldown_ms : int;  (** Release gap after a D-pad or menu button tap. *)
  dialog_cooldown_ms : int;
      (** Wait after pressing A or B on a dialog prompt. *)
  walk_hold_ms : int;
      (** Hold duration when walking forward toward a Trade Table chair. *)
  screen_timeout_ms : int;
      (** Timeout waiting for an expected menu or confirmation screen. *)
  desk_timeout_ms : int;
      (** Timeout waiting for Cable Club desk dialogs or seating. *)
  trade_timeout_ms : int;
      (** Timeout waiting out a trade animation and any evolution prompts. *)
  poll_timeout_ms : int;
      (** Per-iteration frame wait during trade and evolution polling. *)
  max_dialog_presses : int;
      (** Maximum button presses while advancing receptionist or exit dialogs.
      *)
  max_cursor_steps : int;
      (** Maximum D-pad steps while moving the Trade Table cursor to a slot. *)
}
(** Timing and retry limits for live Cable Club steps. *)

val default_config : config
(** Production timings for GBA and Switch Cable Club trading. *)

val next_cursor_button :
  current:Frlg_readers.Trade_center.cursor ->
  target_slot:int ->
  Wire.button option
(** Pure 2-column Trade Table grid navigation: returns the next D-pad button to
    move from [current] toward 1-based [target_slot], or [None] when already
    there. *)

val live_game_steps : ?config:config -> unit -> Link_trade.game_steps
(** Builds {!Link_trade.game_steps} over {!Effects} for one console slot. Must
    be called from inside a thread whose {!Effects} handler is active. *)

val run_on_consoles :
  ?config:config ->
  ?timeouts:Link_trade.timeouts ->
  ?lease_interval_s:float ->
  steps:int Live_run.Multi_console_run.runner_steps ->
  Live_run.Multi_console_run.context ->
  Trade_plan.t ->
  (Link_trade.summary, string) result
(** Validates the [left] and [right] slots in [context], subscribes
    {!Frlg_readers.Trade_center.probes} on each slot inside
    {!Live_run.Multi_console_run.run_phase}, and runs {!Link_trade} to
    completion. *)
