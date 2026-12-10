(** AutoStory's [teach] game action: teaches a move from a move tutor or a TM/HM
    in the TM Case to a party member, ported from the fork's
    [PokemonFRLG_AutoStoryTeach] and [PokemonFRLG_AutoStoryTeachScreens]. The
    args and the choice of move to forget are {!Teach_request}'s. *)

type game_steps = {
  read_party : unit -> Room_policy.member list;
      (** Every member's species and moves, from the overworld and back. *)
  open_tutor : unit -> unit;
      (** Talk to the tutor, YES twice, then on to the party. *)
  open_tm_case : string -> unit;
      (** Bag, TM Case, the row holding the move, USE, on to the party. *)
  choose_slot : int -> unit;  (** Pick the member (from 1) in the party. *)
  forget_move_row : int -> unit;
      (** YES to forgetting, then the 0-based row on the forget list. *)
  return_to_overworld : unit -> unit;
      (** B through "learned <MOVE>!" and out of the menus. *)
}
(** What a teach reads and does on the console, in the order {!teach} runs them.
*)

val console_game_steps : log:(string -> unit) -> game_steps
(** The steps on the console's screens. Each fails through {!Menu_input.fail},
    so they run inside {!Menu_input.run}. *)

val teach :
  log:(string -> unit) ->
  game_steps ->
  Teach_request.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** Reads the party; skips a member that knows the move; otherwise opens the
    tutor or the TM Case, picks the member and forgets the move
    {!Teach_request.pick_forget} picks (when it knows four). [Error] as
    [no_member] or [teach_refused]. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** Registers ["teach"]. *)
