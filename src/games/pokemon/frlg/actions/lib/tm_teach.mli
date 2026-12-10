(** The ["teach_move"] game action: a TM or HM from the TM case taught to a
    party member, over a move the plan names when it knows four. The fork's
    teach step (Programs/AutoStory/PokemonFRLG_AutoStoryTeach on the lab branch
    frlg/check-levels, not in gamepilot/base) decides the same way: the member's
    moves read first and everything decided before the bag opens (a move it
    knows already is done; with four moves, one named to forget that it knows
    and is not an HM move), then BAG, KEY ITEMS, TM CASE, OPEN, the TM, USE, the
    member, the move to forget, and the moves read again: it succeeds only when
    the new move shows and the forgotten one is gone. GamePilot's screens
    differ: the party menu's prompts and the list to forget from are the Rare
    Candy's ({!Rare_candy_steps}, pokefirered party_menu.c [ItemUseCB_TMHM] asks
    as [MonTryLearningNewMove] does), and the TM case is read by its rows' text
    ({!Tm_case}). The decisions run on {!game_steps}; {!Tm_teach_steps} are the
    game's. *)

type teach = {
  item : string;  (** ["tm03"] .. ["tm50"], ["hm01"] .. ["hm08"] *)
  member : Action_args.member;
  replacing : string option;  (** the move to forget, a slug *)
}
(** A plan's teach. *)

val decode :
  ?options:Run_options.t ->
  Json_field.obj ->
  (teach, Pokemon_engine.Failure.cause) result
(** ["teach_move"]'s args: ["item"] (a TM or HM), ["species"] or ["target_slot"]
    (or ["role"], {!Action_args.member}), and an optional ["replacing"].
    [bad_args] naming the field. *)

val describe : teach -> string
(** ["hm07 to blastoise, forgetting bite"]. *)

type moves = {
  tm_names : string list;
      (** the moves TM01 .. TM50 then HM01 .. HM08 teach, as the TM case shows
          them ({!Frlg_text.Tm_moves}) *)
  move_names : (string * string) list;
      (** (slug, name) of every move ({!Frlg_text.Move_names}) *)
}
(** The tables an item's move is found in. *)

val item_move : moves -> string -> (string * string) option
(** The move an item teaches: its slug and its name as the TM case shows it
    ([("waterfall", "WATERFALL")] for ["hm07"]); [None] for no TM or HM. *)

val hm_moves : moves -> string list
(** The slugs of the HMs' moves, which the game will not let a member forget. *)

type game_steps = {
  read_moves : slot:int -> (string list, Pokemon_engine.Failure.cause) result;
      (** From the overworld and back: the member's moves, slugs. *)
  open_item : item:string -> (bool, Pokemon_engine.Failure.cause) result;
      (** From the overworld: the TM case open, the item's row (["hm07"]) and
          USE, on "Teach which POKéMON?" ([true]); or the case without it closed
          back to the overworld ([false]). *)
  choose_member : slot:int -> (unit, Pokemon_engine.Failure.cause) result;
      (** On the party menu: the member chosen (from 1). *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** The party menu's, as a Rare Candy's: the question to forget a move,
          the list to forget from; {!Pokemon_battle.Level_up.Back} is the TM
          case. *)
  through_scene : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** The TM's scene: A (never B, which cancels it) until the TM case. *)
  close_case : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the TM case through the bag to the overworld. *)
  log : string -> unit;
}
(** The steps in the game this module can take: what it reads and does on the
    overworld, the bag, the TM case, the party menu and the TM's scene. *)

(** How a teach ended. *)
type outcome =
  | Known  (** the member knew the move already: nothing pressed *)
  | Learned  (** taught, and the moves read after show it *)

val run :
  game_steps ->
  hm_moves:string list ->
  slot:int ->
  item:string ->
  move:string ->
  string option ->
  (outcome, Pokemon_engine.Failure.cause) result
(** The item, which teaches [move] (a slug, {!item_move}), taught to the member
    in [slot] over the move named, if any. Fails as [teach_refused] before any
    press (four moves and none named to replace, one it does not know, or an HM
    move; repeats: the plan has to change), [not_in_case], [teach_failed] (a
    prompt the steps did not answer: the screen is left where it stood),
    [not_learned] (the moves read after), or a game step's cause. *)
