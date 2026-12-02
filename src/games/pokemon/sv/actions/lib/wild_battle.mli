(** Wild battle species check, Poké Ball catching, and fleeing for SV.

    Species identification opens the battle Check Status ([Y]) overlay and reads
    {!Sv_readers.Battle_status_card.match_target} against uploaded 2D species
    sprite templates (language-independent), then presses [B] to return to the
    battle menu.

    Catching presses [X] (Poké Ball shortcut) then [A] to throw, then watches
    for either the overworld (caught, while gently clearing Pokédex / post-catch
    dialogs with [B] so nicknames are declined) or the battle menu returning
    (broke out, retry up to [max_balls]).

    Fleeing navigates to the Run slot (slot 3) on the battle menu and presses
    [A], retrying if the wild Pokémon blocks escape. *)

(** Outcome of throwing a single Poké Ball from the battle menu. *)
type throw_outcome =
  | Caught  (** Overworld returned after throwing a ball. *)
  | Broke_out  (** Battle menu returned; ball did not catch. *)
  | Throw_timeout  (** Neither overworld nor battle menu returned in time. *)

(** Outcome of a single attempt to flee from a wild battle. *)
type flee_outcome =
  | Fled  (** Overworld returned. *)
  | Blocked  (** Battle menu returned (could not escape). *)
  | Flee_timeout  (** Neither overworld nor battle menu returned in time. *)

type game_steps = {
  open_status_card : unit -> (Effects.measurements, string) result;
      (** Press [Y] from the battle menu and return measurements once
          {!Sv_readers.Battle_status_card.is_open} holds. *)
  close_status_card : unit -> (unit, string) result;
      (** Press [B] and wait for {!Sv_readers.Battle_menu.read} to return. *)
  throw_poke_ball : unit -> throw_outcome;
      (** Press [X] then [A] from the battle menu and wait for either overworld
          (clearing post-catch screens with [B]) or the battle menu returning.
      *)
  attempt_flee : unit -> flee_outcome;
      (** Move to Run (slot 3) and press [A], waiting for overworld or battle
          menu. *)
  log : string -> unit;  (** Record a progress line. *)
}
(** What {!Wild_battle} reads and does in the game. *)

val live_game_steps :
  picture:Wire.box ->
  targets:Sv_readers.Battle_status_card.target list ->
  log:(string -> unit) ->
  game_steps
(** Real Switch steps backed by {!Effects} and {!Sv_readers}. *)

val check_species :
  ?min_score:float ->
  game_steps ->
  Sv_readers.Battle_status_card.target list ->
  ((string * float) option, string) result
(** Press [Y], read the opponent's species sprite against [targets], and press
    [B] back to the battle menu. *)

val catch_with_poke_ball : ?max_balls:int -> game_steps -> (int, string) result
(** Throw Poké Balls until caught or [max_balls] (default [10]) are spent.
    Returns [Ok balls_thrown] on capture. *)

val flee_wild : ?max_attempts:int -> game_steps -> (unit, string) result
(** Attempt to flee until overworld returns or [max_attempts] (default [5])
    fail. *)
