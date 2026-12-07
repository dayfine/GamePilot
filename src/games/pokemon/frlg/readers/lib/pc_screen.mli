(** Reader: what shows during a PC deposit, from one frame. Ported from the
    fork's Inference/Box/PokemonFRLG_PcScreenReader ([read_pc_screen()]), the
    same patches and thresholds. [Overworld] is any frame with none of the
    screens, which a frame between two menus can look like: the caller confirms
    it on a later frame. Where we differ: colour ranges are per channel (the
    fork sums the three), the box chooser's patch avoids long box names, and
    under WITHDRAW the Pokémon's menu reads {!withdraw_shift} pixels left. *)

type screen =
  | Overworld
  | Text  (** A message waiting for a button. *)
  | Pc_list  (** "Which PC should be accessed?". *)
  | Storage_menu  (** WITHDRAW, DEPOSIT, MOVE POKéMON, MOVE ITEMS, SEE YA!. *)
  | Party_panel
      (** DEPOSIT's box screen: the hand on the party (0-5, 6 CANCEL). *)
  | Box_grid  (** A box screen that is none of the others. *)
  | Mon_menu
      (** A Pokémon's menu (STORE, SUMMARY, MARK, RELEASE, CANCEL), with a
          visible cursor arrow. *)
  | Box_chooser  (** "Deposit in which BOX?". *)
  | Yes_no
      (** "Continue BOX operations?" YES/NO, with a visible cursor arrow. *)
  | Other  (** A fade, a frame between two screens. *)

type view = { screen : screen; cursor : int option }
(** The cursor's row (a menu, the party panel; YES/NO: 0 YES, 1 NO), when read.
*)

val probes : Wire.probe_spec list
val read : Effects.measurements -> view

val box_screen_shown : Effects.measurements -> bool
(** The box screen shows, whatever is over its grid: the PKMN DATA panel's
    lilac, the screen not dark. {!read} can take a yellow wallpaper's grid
    (Savanna, Box 4's default) for the box chooser; this does not look at the
    grid. *)

val screen_name : screen -> string
(** ["storage menu"], as the fork's [pc_screen_name()]. *)

val withdraw_shift : int
(** 8: how far left of STORE's a box Pokémon's menu under WITHDRAW sits, since
    WITHDRAW is wider (English; another language needs its own measure). Also
    {!Frlg_text.Text_lines.pc_withdraw_menu_row}'s shift. *)

val storage_menu_rows : int
(** 5. *)

val party_panel_rows : int
(** 7: the lead, five slots, CANCEL. *)
