(** Moves Pokémon between PC boxes in MOVE POKéMON
    (docs/design/frlg/FRLG-Shiny-Living-Dex.md, section 4): Box 1 found by the
    Stars wallpaper, the box title scrolled the shorter way around the 14 boxes,
    PKMN DATA's species checked before [MOVE] and after [PLACE], any occupied
    target refused ([SHIFT]), and the hand moved the shortest way ({!Box_hand}),
    never over Box 3 position 0 (0x0351). Labels and species are matched in
    English. New: the fork has no PC living-dex mover. *)

type game_steps = {
  open_move_pokemon : unit -> unit;
  press : Wire.button -> unit;
  is_stars : unit -> bool;
  title_box : unit -> int option;
      (** With the hand on the title, the box whose new game's name it reads,
          BOX1 to BOX14 ({!Frlg_text.Box_title}). *)
  wait_again : unit -> unit;  (** Before a second look at one title. *)
  read_species : unit -> string option;
  read_menu_row0 : unit -> string option;
  close : unit -> unit;
}
(** What {!run} reads and does in the game. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** Live game steps over MOVE POKéMON's box screen. *)

val find_box1 : game_steps -> int -> (unit, Pokemon_engine.Failure.cause) result
(** With the hand on the box title, RIGHT until the Stars wallpaper shows, at
    most this many times: Box 1. Fails as [box_one_unread]. *)

val shows_box1 : game_steps -> bool
(** With the hand on the title, whether the box shown is marked as Box 1: named
    BOX1, or Stars under a name of the player's own. Another box may carry the
    mark too, until {!find_named_box1} has found one only. *)

val find_named_box1 : game_steps -> (int, Pokemon_engine.Failure.cause) result
(** How many RIGHTs from the box shown to Box 1, all 14 looked at and the same
    one shown again: the box named BOX1, or the one with Stars under a name of
    the player's own. Fails as [box_one_unread], with no retry, when no box or
    more than one is so marked. *)

val scroll_title : game_steps -> from:int -> to_:int -> unit
(** On the box title, from box [from] to box [to_] the shorter way round. *)

val hand_to :
  game_steps ->
  box:int ->
  from:Box_hand.spot ->
  to_:Box_hand.spot ->
  (unit, Pokemon_engine.Failure.cause) result
(** The hand moved the shortest way ({!Box_hand.path}) in [box], never over Box
    3's position 0 on the way. Fails as [box_hand_no_path] for a spot off the
    screen. *)

val from_title_to_pos :
  game_steps -> box:int -> int -> (unit, Pokemon_engine.Failure.cause) result
(** From the box title to this row-major position in [box] ({!hand_to}). *)

val from_pos_to_title :
  game_steps -> box:int -> int -> (unit, Pokemon_engine.Failure.cause) result
(** From this position in [box] back to the box title ({!hand_to}). *)

val repeat_press : game_steps -> int -> Wire.button -> unit
(** Presses this button [n] times, doing nothing when [n <= 0]. *)

val read_species : game_steps -> string option
(** PKMN DATA's species, read twice before giving up. *)

val slot_label : Living_dex_plan.slot -> string
(** ["Box <b> pos <p>"] (1-based position) for logs and error messages. *)

val expect_species :
  game_steps ->
  cause:string ->
  where:string ->
  string ->
  (unit, Pokemon_engine.Failure.cause) result
(** PKMN DATA reads this species (two looks), else fails as [cause]. *)

val expect_grab_menu :
  game_steps -> where:string -> (unit, Pokemon_engine.Failure.cause) result
(** The open menu's top row reads MOVE; else B and [move_menu_unexpected]. *)

val expect_place_menu :
  game_steps -> where:string -> (unit, Pokemon_engine.Failure.cause) result
(** The open menu's top row reads PLACE; SHIFT is B and [move_slot_occupied],
    anything else B and [move_menu_unexpected]. *)

val run :
  log:(string -> unit) ->
  game_steps ->
  ?intake_box:int ->
  Living_dex_plan.move list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Executes [moves] in one PC session and optionally leaves the PC on
    [intake_box] (1..14) before closing back to the overworld. Fails with
    [box_one_unread], [move_species_mismatch], [move_slot_occupied],
    [move_menu_unexpected], or [move_place_unconfirmed]. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [move_pokemon], args [{"moves": [...], "intake_box": 4}] ([intake_box]
    optional). *)
