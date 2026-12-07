(** Moves Pokémon between PC boxes in MOVE POKéMON
    (docs/design/FRLG-Shiny-Living-Dex.md, section 4): Box 1 found by the Stars
    wallpaper, the box title scrolled the shorter way around the 14 boxes, PKMN
    DATA's species checked before [MOVE] and after [PLACE], any occupied target
    refused ([SHIFT]), and the hand never passed over Box 3 position 0 (0x0351).
    Labels and species are matched in English. New: the fork has no PC
    living-dex mover. *)

type game_steps = {
  open_move_pokemon : unit -> unit;
  press : Wire.button -> unit;
  is_stars : unit -> bool;
  read_species : unit -> string option;
  read_menu_row0 : unit -> string option;
  close : unit -> unit;
}
(** What {!run} reads and does in the game. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** Live game steps over MOVE POKéMON's box screen. *)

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
