(** The SID Finder: from a new game's name screen with the player's name typed,
    times the name's OK and the intro's last A so the trainer IDs are drawn at a
    target advance, reads the TID off the Trainer Card and lists the SIDs the
    advances around the target give it ({!Frlg_rng.Sid_candidates}).

    Port of [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_SidHelper.cpp]
    with its presses and timings, from the name screen to the TID read; English
    only, and where else it differs is listed in the [.ml]. *)

type plan = {
  target_advances : int;
      (** Odd, as {!Frlg_rng.Sid_candidates.check_target}. *)
  candidates : int;  (** How many SIDs to list, 1 to 11. *)
  record_ids : bool;
      (** Keep the TID and the target's SID as the console's trainer ids
          ({!Trainer_ids.record}), for the RNG actions that follow on this save.
      *)
}
(** One run's choices. *)

type game_steps = {
  submit : Wire.command list -> unit;  (** The blind presses, in one batch. *)
  intro_ended : unit -> bool;
      (** The screen went black after the intro's last text (the fork's 10 s),
          then its end awaited (10 s more, going on anyway) and 2 s waited. *)
  open_trainer_card : unit -> bool;
      (** From the overworld: the Start menu, the player's row, the card's front
          shown. *)
  back_out : unit -> unit;  (** B mashed 2 s after a failed open. *)
  read_tid : unit -> int option;  (** The open card's 5 digits. *)
  close_card : unit -> unit;  (** Back to the overworld. *)
  log : string -> unit;
}
(** What the finder reads and does in the game. *)

val card_attempts : int
(** 5: the fork's tries at opening the card. *)

val name_screen_presses : target_advances:int -> Wire.command list
(** On the name screen: START to the OK, its A (the SID's wait starts), the A
    presses past Oak's lines and the rival's name list (Down, A on the default
    name), the timed A ({!Frlg_rng.Sid_candidates.timed_wait_ms}) and the A that
    ends the text and draws the IDs. Each A held 200 ms. *)

(** How a run ended. *)
type end_ =
  | Listed of int * Frlg_rng.Sid_candidates.candidate list
      (** The TID read and the SIDs listed. *)
  | No_black_screen  (** The intro's black screen never came. *)
  | No_trainer_card  (** The card did not open in {!card_attempts} tries. *)
  | Tid_unread  (** The card showed but its ID did not read. *)

val run : game_steps -> plan -> end_
(** The presses, the intro's end, the card (each failed try backed out of), the
    TID and its candidates, each logged; the card closed once read. *)

val failure_code : end_ -> string option
(** [None] for [Listed]; else ["sid_no_black_screen"], ["sid_no_trainer_card"]
    or ["sid_tid_unread"]. *)

val declared : Run_options.declared list
(** The program's options: [target_advances] (odd, 2275 to 99999, default 3001)
    and [candidates] (1 to 11, default 5). *)

val decode : options:Run_options.t -> Json_field.obj -> (plan, string) result
(** The run options [target_advances] and [candidates] when given, else the
    action's args of those names, else the fork's defaults (3001 and 5); the
    target checked. [record_ids] is the action's arg alone (default [false]). *)

val target_sid : plan -> Frlg_rng.Sid_candidates.candidate list -> int option
(** The SID listed at the plan's target advance, the one kept by [record_ids].
*)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  console_id:string option ->
  (string * Pokemon_engine.Game.game_action) list
(** [sid_finder]: {!decode}, {!run}, and with [record_ids] the TID and
    {!target_sid} kept for [console_id] and the [game] option (FireRed without
    it); [no_console] without a console, before a press; [sid_not_recorded] on a
    failed write. Every failure repeats: the IDs are drawn once. *)
