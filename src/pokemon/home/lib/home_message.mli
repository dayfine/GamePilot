(** Pokémon HOME's message box ({!Home_menus.message_box}), accepted with A. The
    one seen so far is the warning that Pokémon marked "?" reach fewer games
    once saved: on console A (2026-12-05) it showed 0.4 s after the A that
    dropped HOME 284's group, holding a "?" Drowzee, into the game's box 24, and
    dimmed the boxes behind it until answered. GamePilot's own: the sync accepts
    it and carries on. *)

type game_steps = {
  dismiss : unit -> bool;
      (** Press A; whether the message box is gone after it. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What {!accept} reads and does in the game. *)

val max_presses : int
(** 3. *)

val accept : game_steps -> what:string -> (unit, string) result
(** The message box shows: press A until it is gone, {!max_presses} at most, and
    log that the warning was accepted after [what] ("the deposit of HOME 284
    into game box 24"); an error ending "; Pokémon HOME left open, unsaved" when
    it stays. *)

val accepted : what:string -> string
(** The log line of an accepted warning: "HOME warns that '?' Pokémon will reach
    fewer games after saving ([what]); accepted." *)

val shows_now : Effects.measurements -> bool
(** {!Home_menus.message_box}. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** A (100 ms, released 300), then the message box gone 1.2 s later and again
    0.3 s after that. *)
