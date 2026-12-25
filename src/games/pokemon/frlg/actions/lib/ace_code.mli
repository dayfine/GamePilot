(** frlg.ace's 01-enter-code (docs/design/frlg/FRLG-ACE-Execution.md, "The
    program"): the boxes checked, then all 14 box names set to the code of the
    item the run's [item] option names ({!Ace_presets}), from the overworld
    facing a Pokémon Center's PC and back there. New, not in the fork, which has
    no ACE.

    Each box is found by its title ({!Frlg_text.Box_title}) and told by its new
    game's wallpaper, which no name changes: Boxes 12 to 14 are all named [A]. A
    wallpaper the player changed fails before anything more is pressed. *)

(** What the title's bar shows. *)
type wallpaper_read = Title_wallpaper.t =
  | No_box_screen
      (** No frame came, or the frame does not show the box screen
          ({!Frlg_readers.Pc_screen.box_screen_shown}). *)
  | Shows of Frlg_readers.Pc_box_screen.wallpaper option
      (** The box screen, its bar showing this one of the new game's four
          wallpapers ({!Frlg_readers.Pc_box_screen.title_wallpaper}); [None] for
          any other. *)
  | Stars
      (** The box screen, its bar showing the Stars wallpaper
          ({!Frlg_readers.Box_wallpaper.stars}), accepted on Box 1 alongside its
          default Forest wallpaper. *)

type game_steps = {
  open_move_pokemon : unit -> unit;
      (** From the overworld facing the PC to MOVE POKéMON's box screen, the
          hand on the shown box's first slot. *)
  press : Wire.button -> unit;  (** A press and its wait. *)
  read_title : string list -> string option;
      (** Which of these the box title reads, if any. *)
  read_wallpaper : unit -> wallpaper_read;
      (** What the title's bar shows, from one frame. *)
  read_grid : unit -> bool list option;
      (** With the hand on the title, which of the shown box's 30 slots hold a
          Pokémon, row-major, from one frame
          ({!Frlg_readers.Pc_box_occupancy.occupied}). *)
  ace_at_hand : unit -> bool;
      (** The slot under the hand shows species 0x0351 as frlg.ace_setup leaves
          it ({!Ace_mail.slot_verdict} for Box 3 slot 1). *)
  name_title : others:string list -> string -> unit;
      (** With the hand on the title, the box renamed and read back
          ({!Box_rename.name_on_title}). *)
  close : unit -> unit;  (** Out of the box screen and the PC. *)
}
(** What the checks and the typing read and press in the game. *)

val empty_slots : (int * int list) list
(** The slots that must be empty before the code is typed: Box 13 slot 7 on and
    all of Box 14 (pomeg's FRLG FAQ: 0x0351's long name runs over Box 13 slots
    7-9 now and then; the code slides through their zero words into the box
    names). *)

val check_boxes : game_steps -> log:(string -> unit) -> Ace_presets.t -> unit
(** Box 3 slot 1 shows 0x0351 on PKMN DATA, and {!empty_slots} are empty on each
    box's grid. Fails as [ace_box_lost] (boxes miscounted), [ace_box_wallpaper]
    (a wallpaper not the default), [ace_box_unread] (no box screen, twice),
    [ace_not_in_slot] or [ace_box_not_empty]. *)

val enter_code :
  game_steps ->
  log:(string -> unit) ->
  Ace_presets.t ->
  Ace_presets.item ->
  unit
(** Every box's title read and, unless it reads the item's name already, renamed
    to it: a title that reads none of the names is retyped. Fails as
    [ace_box_lost], [ace_box_wallpaper], [ace_box_unread], or as
    {!Box_rename.name_on_title} does. *)

val check_code :
  game_steps ->
  log:(string -> unit) ->
  Ace_presets.t ->
  Ace_presets.item ->
  unit
(** The entered code read back, nothing typed: every box's title, the partner in
    Box 3 slot 2, then {!check_boxes} last, since the hand on 0x0351 can leave a
    Bad EGG on the code's way. Fails as [ace_code_wrong], [ace_partner_missing],
    or as {!check_boxes} does. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** {!Ace_trigger.screen_game_steps}'s reads (the grid among them) and presses,
    {!Box_rename.screen_game_steps}'s naming, and the wallpaper read from one
    frame ({!Ace_trigger.box_reading}) with the hand on the title. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [ace_check_boxes], [ace_enter_code] and [ace_check_code], no args: the code
    is the one of the run's [item] option; an item not in the table, or no
    [item] option, fails as [bad_args] before anything is pressed. *)
