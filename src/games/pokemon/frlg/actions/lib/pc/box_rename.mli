(** Renames the box the PC shows: from the overworld facing a Pokémon Center's
    PC, MOVE POKéMON's box screen ({!Pc_box}), A on the box title, NAME on its
    menu, the name typed ({!Naming_entry}), and the title read back; then out to
    the overworld. The title must read [from] first, so a plan names the box by
    its current name; one that reads [to] already is left as it is. Menu labels
    and title are matched in English. New, not in the fork, which never renames
    a box. *)

type rename = { from : string; to_ : string }
(** The box's name now and the one to give it. *)

type game_steps = {
  open_move_pokemon : unit -> unit;
      (** From the overworld facing the PC to MOVE POKéMON's box screen
          ({!Pc_box.to_box_screen}). *)
  read_title : string list -> string option;
      (** Which of these the box title reads, if any. *)
  read_menu_label : int -> string option;
      (** What row [i] of the title's menu reads: JUMP, WALLPAPER, NAME or
          CANCEL. *)
  read_menu_row : unit -> int option;  (** The title menu's arrow. *)
  await_naming_screen : unit -> bool;
      (** The naming screen shows, on its capitals. *)
  type_name : string -> unit;  (** {!Naming_entry.type_text}. *)
  await_box_screen : unit -> bool;  (** Back on the box screen. *)
  press : Wire.button -> unit;  (** A press and its wait. *)
  close : unit -> unit;
      (** Out of the box screen and the PC ({!Pc_box.leave}). *)
}
(** What the rename reads and presses on the game. *)

val name_row : int
(** 2: NAME on the title's menu. *)

val name_on_title :
  game_steps -> log:(string -> unit) -> others:string list -> string -> unit
(** With the hand on the box screen's title: A, NAME on its menu, the name typed
    and OK, then the title read back against the name and [others] (what it may
    still read); fails as {!run} does after its first read. *)

val run : game_steps -> log:(string -> unit) -> rename -> unit
(** Fails as [box_name_not_from] (the title reads neither name),
    [box_menu_missing], [box_menu_cursor] (no NAME, or the arrow does not reach
    it), [naming_no_screen], {!Naming_entry.type_text}'s causes, or
    [box_name_wrong] (the title does not read the new name after OK). *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** The real reads and presses: the PC opened and closed as {!Pc_box} does, the
    title by {!Frlg_text.Box_title}, the menu's rows by their glyphs and its
    arrow ({!Frlg_readers.Pc_box_screen}), the naming screen
    ({!Frlg_readers.Naming_screen}) and the box screen by its data panel. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [rename_box], args [{"from": <name>, "to": <name>}]. *)
