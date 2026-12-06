(** Sword and Shield: pick a uniform number at Motostoke Stadium's sign-up desk.
    A through the desk's dialog opens the Switch's number keyboard
    ({!Switch.Number_keyboard}), whose cursor starts on 1; the next A types a 1,
    which lights OK; + then accepts the number (no yes/no follows). Played on
    console B (2026-12-06). New code, no fork counterpart. *)

type game_steps = {
  ok_lit : unit -> bool;
      (** Whether the number keyboard's OK key is lit
          ({!Switch.Number_keyboard.ok_lit}). *)
  submit : Wire.command list -> unit;  (** Send inputs and wait for them. *)
  now : unit -> float;  (** Current monotonic time in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What the uniform number step reads and does in the game. *)

val run :
  game_steps -> timeout_ms:int -> (unit, Engine_run.Failure.cause) result
(** A until OK is lit, then +. [Error] (cause [keypad_not_seen]) when OK is not
    lit within [timeout_ms]. *)
