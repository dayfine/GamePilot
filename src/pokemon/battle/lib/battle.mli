(** A battle's game steps: the verbs it is played with, as a record of functions
    ({!game_steps}), so the {!Scripted_battle} runner runs on any game's battle
    adapter or test fake.

    Slots count from 0. Move slots count from 0 in menu order. Party slots as
    the party list shows them in battle, which is battle order: the members out
    first, so a switch changes which member a slot holds. *)

(** Where a move goes. A target cursor only shows in a double battle, for a move
    that hits one battler, while more than one other battler stands. *)
type target =
  | Default
      (** No cursor expected: a single battle, a move that hits a side or the
          user. Should a cursor show anyway, A takes its start, the foe on the
          left. *)
  | Ally  (** the partner *)
  | Foe_left  (** the foe on the left *)
  | Foe_right  (** the foe on the right *)

(** What the battle asks for next. *)
type event =
  | Action_menu
      (** FIGHT / BAG / POKEMON / RUN for the next battler: one command is due.
          A double battle asks twice a turn. *)
  | Switch_in
      (** The game opened the party list itself: a battler fainted and a member
          must be sent in. *)
  | Level_up
      (** A member's level-up stats box showed; {!Level_up} handles it and any
          moves or evolutions that follow. *)
  | Move_learn
      (** A YES/NO with the player's battler out: "Delete a move to make room
          for ...?", handed to {!Level_up}. *)
  | Evolution
      (** An evolution scene after a level-up in this battle, handed to
          {!Level_up}. *)
  | Use_next
      (** A YES/NO with the player's battler gone and the foe's HP box up: "Use
          next POKéMON?" in a wild battle. *)
  | Switch_offer
      (** A trainer's "Will ... change POKéMON?" before their next Pokémon (the
          Shift battle style): a YES/NO that reads as {!Move_learn} until its
          text is read. *)
  | Battle_over
      (** no battle on screen for a while after one showed, or at once a YES/NO
          with both HP boxes gone: a caught Pokémon's nickname question *)
  | Timed_out  (** none of these within the time given *)
  | Stalled of string
      (** The steps gave up before the time given: nothing showed to press or
          answer for too long. The string says what they waited for. *)

(** What came of a move chosen. *)
type move_result =
  | Chosen  (** the move was selected *)
  | Refused
      (** The game turned it down (no PP left, Disable) and the action menu is
          back. *)
  | Blocked
      (** The game turned it down for now with a message, PP left, and the
          action menu is back: in FRLG, Taunt (Disable and Torment show the same
          way). A switch out clears it. *)
  | Other_move of string
      (** The slot holds this move, not the one the script names; the steps went
          back to the action menu without choosing. *)
  | Not_done of string  (** the steps could not make the choice: why *)

type 'pocket item = {
  pocket : 'pocket;  (** the game's bag pocket holding the item *)
  row : int;  (** from 0 at the top of the pocket *)
  on_slot : int option;  (** the party slot it is used on, if it asks for one *)
}
(** A bag item used from the action menu. *)

type 'pocket game_steps = {
  next_event : timeout_ms:int -> event;
      (** Plays the battle on (text) until it asks for something, enters a
          level-up or evolution, ends, or [timeout_ms] passes ({!Timed_out}).
          Steps that also watch for a stall return {!Stalled} sooner. *)
  use_move : slot:int -> target:target -> expect:string option -> move_result;
      (** From the action menu: FIGHT, the move in [slot], its target. With
          [expect], the move's name is checked first where the steps can read
          it. *)
  switch_to : slot:int -> bool;
      (** From the action menu: POKEMON and SHIFT to [slot]. False, back at the
          action menu, if the game refused (the member out already, fainted). *)
  send_in : slot:int -> bool;
      (** On {!Switch_in}'s party list: SHIFT to [slot]. False if the list
          stayed open. *)
  run : unit -> unit;
      (** From the action menu: RUN. Whether it worked shows in the next event:
          {!Battle_over}, or the action menu again. *)
  use_item : 'pocket item -> bool;
      (** From the action menu: BAG, the item, its target. False if the bag did
          not show the pocket or did not close. *)
  level_up : Level_up.game_steps;
      (** The battle's {!Level_up.game_steps}, used on {!Level_up},
          {!Move_learn} and {!Evolution}. *)
  answer_use_next : bool -> unit;
      (** On {!Use_next}: YES or NO; on {!Switch_offer}, NO (B). *)
  active_hp_low : unit -> bool;
      (** Whether the active battler needs an item first: low HP, or a status
          the game steps cure. May be asked twice at one menu, after an item
          failed; answers [false] for a cure found missing, and where HP is not
          read. *)
  choose_slots : unit -> int list option;
      (** Optional per-turn move-slot preference (e.g. ranked against the active
          foe); [None] keeps the script's static [Attack] slot order. *)
}
(** The verbs a battle is played with. *)

val target_name : target -> string
(** A short label for a move target. *)

val event_name : event -> string
(** A short label for a battle event. *)
