(** A field move chosen from the party menu where no overworld prompt asks for
    it: START, POKéMON, the member whose menu lists the move, its row, then the
    field effect waited out. The ["cut_from_party"] game action uses it for Cut
    at Six Island's Ruin Valley door: pokefirered's [SetUpFieldMove_Cut]
    (src/fldeff_cut.c) opens the Dotted Hole when [CutMoveRuinValleyCheck]
    (src/field_specials.c) holds, the player on Ruin Valley (24, 25) facing
    north, and no tree is there to ask "use CUT?". GamePilot's own: the fork
    cuts only trees. The party-menu path is {!Fly}'s, ported from the fork's
    AutoStory fly step; where Fly takes its member's slot from the run, this
    action finds the member by reading each menu for the move, unless the plan
    gives a ["slot"]. *)

type game_steps = {
  open_party : unit -> (int, Pokemon_engine.Failure.cause) result;
      (** START, POKéMON: the party read, and how many members it shows. *)
  open_member_menu :
    int -> (Member_menu_moves.t option, Pokemon_engine.Failure.cause) result;
      (** The member in that slot (from 1) chosen, its menu read once drawn;
          [None] when no menu was read. *)
  back_to_party : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** B from a member's menu, back to the party. *)
  choose_row : int -> (unit, Pokemon_engine.Failure.cause) result;
      (** The member menu's row (SUMMARY's is 0) chosen until the menu goes. *)
  party_still_open : unit -> bool;
      (** After the move's row: the party still shows ("Can't use that here."),
          read once the menu's fade has had its time. *)
  await_field_effect : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Back on the overworld, the move's picture and its effect waited out to
          a quiet overworld. *)
}
(** What using the move from the party does in the game. *)

val use :
  game_steps ->
  move:string ->
  slot:int option ->
  (int, Pokemon_engine.Failure.cause) result
(** Opens the party; then the given slot's menu, or each member's from slot 1
    until one lists [move] (a slug of {!Member_menu_moves}, ["cut"]), B back to
    the party from each that does not; chooses the move's row and waits out its
    effect. The slot used, or fails: [field_move_menu_unread] (a menu or its
    field moves not read), [no_field_move_user] (repeats; no member, or not the
    given slot's, lists the move), [field_move_unavailable] (repeats; the game
    refused it here: the party stayed open), or a step's own cause. *)

val slot_of_args :
  action:string ->
  Json_field.obj ->
  (int option, Pokemon_engine.Failure.cause) result
(** The args' optional ["slot"] (1 to 6); [bad_args] when it is not one. *)

val party_fade_ms : int
(** 1500: after the move's row, the party's fade out to the overworld before the
    party is looked for ([party_still_open]). *)

val checkpoint_game_steps : log:(string -> unit) -> move:string -> game_steps
(** The steps on the console; the caller has {!Frlg_readers.Member_menu.probes}
    and {!Menu_input.probes} subscribed ({!run} does). *)

val run : move:string -> Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The game action for [move], its args' ["slot"] optional. *)
