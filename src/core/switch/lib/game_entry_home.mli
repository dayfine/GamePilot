(** Shared HOME-menu steps, screen readings and press timings for {!Game_entry}:
    ported from the fork's NintendoSwitch_Settings.cpp (ConsoleSettings' button
    and scroll defaults) and NintendoSwitch_GameEntry.cpp (ensure_at_home and
    go_home).

    Differs, deliberately: a dimmed HOME counts as HOME (a HOME press there
    would resume the game). *)

type press_timings = {
  button_hold_ms : int;  (** How long a standard button press is held (ms). *)
  home_cooldown_ms : int;
      (** Cooldown after a HOME press before the next input (ms). *)
  dpad_ms : int;
      (** Hold and cooldown for one D-pad step on HOME or user select (ms). *)
  scroll_delay_ms : int;
      (** Cooldown of one fast menu scroll step (held for twice this, ms). *)
  settings_to_home_delay_ms : int;
      (** Total duration after HOME to return focus to tile 1 (ms). *)
}
(** ConsoleSettings' Pro Controller button and scroll timings. *)

val press : press_timings
(** Default button and scroll timings for {!Game_entry}. *)

type watch_holds = {
  watcher_ms : float;  (** Hold time for HOME, user select and popups (ms). *)
  black_ms : float;  (** Hold time for the post-launch black screen (ms). *)
}
(** How long a screen must hold steady before {!Game_entry} counts it. *)

val holds : watch_holds
(** Default watcher hold durations for {!Game_entry}. *)

(** Screens {!Game_entry} tells apart around HOME. *)
type screen =
  | Close_game  (** The "Close software?" popup ({!Close_game_popup}). *)
  | Home  (** Switch HOME menu, lit or dimmed ({!Home_screen}). *)
  | User_select  (** "Who is using the software?" ({!Home_screen}). *)

val screen_of : Effects.measurements -> screen option
(** Classifies one frame's measurements into a {!screen}, or [None] elsewhere.
*)

val screen_is : screen -> Effects.measurements -> unit option
(** Matches a single {!screen}, returning [Some ()] while it shows. *)

val ensure_at_home : log:(string -> unit) -> (unit, string) result
(** Waits for Switch HOME, pressing HOME between retries until it reads or
    retries are exhausted. *)

val go_home : log:(string -> unit) -> (unit, string) result
(** Presses HOME once and then {!ensure_at_home}. *)
