(** The PC's box walk that the withdraw ({!Pc_withdraw_steps}) runs: the
    opening, from the overworld facing a Pokémon Center's PC to WITHDRAW
    POKéMON's box screen, and the hand's walk over a box's 30 slots and on to
    the next box. Pure. Moved out of {!Pc_withdraw_steps} unchanged in
    behaviour.

    The opening: A at the PC, on a message a wait first and B only at the second
    settled look in a row (as {!Pc_deposit_steps}: "Which PC should be
    accessed?" has the PC list right behind it in pokefirered pc.inc, so a B on
    the first look can cancel the list), A on the PC list's top row ("BILL'S PC"
    or "SOMEONE'S PC") once read, A on WITHDRAW POKéMON once read (UP toward it
    from a lower row). The box screen opens on the box the PC was last left on,
    the hand on its first slot (pokefirered [InitCursor]). The hand goes along
    the box's 30 slots, row by row, RIGHT on the first row, LEFT on the second
    (DOWN between them). A slot whose panel shows something but no species yet
    gets a second look.

    Between boxes the hand goes to the box title with START, from a slot or the
    buttons alike (pokefirered pokemon_storage_system_data.c,
    [HandleInput_InBox_Normal] and [HandleInput_OnButtons]; five UPs from the
    last row once ended a row short, on the buttons, console B 2026-11-30), LEFT
    or RIGHT there once per box over (the caller's [scrolls]), then DOWN, which
    puts it on the box's slot 2, and LEFT twice. The box title scrolls on LEFT
    and RIGHT in any Button Mode, but L and R scroll only in Button Mode LR, and
    in the default HELP mode L opens the help (pokefirered
    pokemon_storage_system_data.c, [HandleInput_BoxTitle]; seen on console B,
    2026-11-30). The fork's box change (PokemonFRLG_BoxOrganization.cpp) presses
    R or L once per box, which assumes LR mode: this deliberately differs,
    keeping the fork's timing of each box over. *)

type look = {
  view : Frlg_readers.Pc_screen.view;
  label : string option;  (** The text of the cursor's row, when read. *)
  species : string option;
      (** The species slug PKMN DATA shows, on a box screen, when read. *)
  panel_empty : bool option;
      (** PKMN DATA is flat: the hand is over an empty slot
          ({!Frlg_readers.Pc_box_screen.panel_occupied}). *)
  holds_item : bool option;
      (** PKMN DATA's held-item line has text
          ({!Frlg_readers.Pc_box_screen.holds_item}). *)
}
(** One look at the PC's screen: the view, the cursor row's label, and on a box
    screen PKMN DATA's species and whether it is blank. *)

(** Where the walk is. *)
type walk =
  | Opening of { booted : bool; boot_looks : int; message_seen : bool }
      (** At the PC, on the way to WITHDRAW POKéMON's box screen. *)
  | Browsing of { box : int; slot : int; blank_looks : int }
      (** The hand on this slot of the walk (0..29) in the [box]th box walked
          (0: the one the PC opened on). *)
  | Turning of { presses : Pc_deposit_steps.press list; box : int }
      (** On the way to the [box]th box walked: these presses still to go. *)

(** What the hand's slot shows. *)
type slot_read =
  | Off_screen  (** No box screen: wait. *)
  | Shows of { species : string; holds : bool }
      (** PKMN DATA names a species, and its item line read. *)
  | Look_again of walk
      (** The panel shows something but no species yet: one more look. *)
  | Passed  (** Empty, or nothing read after {!blank_reads} looks: on. *)

(** Where {!next_slot} goes. *)
type moved =
  | Moved of walk * Pc_deposit_steps.press
      (** The next slot, or the first press toward the next box. *)
  | Out_of_boxes  (** The last slot of the last box to walk. *)

val withdraw_row : string
(** ["WITHDRAW POKéMON"], matched in English: another language's game needs its
    own label. *)

val box_slots : int
(** 30: six columns, five rows (pokefirered [IN_BOX_COUNT]). *)

val total_boxes : int
(** 14 (pokefirered [TOTAL_BOXES_COUNT]). *)

val slot_position : int -> int
(** Row-major position (0..29, [row * 6 + col]) of the walk's [k]th slot (0..29,
    which snakes right on even rows and left on odd rows). *)

val box_change_presses : int
(** 6: the most presses a change of box takes (START, RIGHT twice on the title,
    DOWN, LEFT twice), each of which may wait out a screen that does not settle;
    the withdraw's and the census's look budgets count it. *)

val blank_reads : int
(** 2: looks at a slot whose panel shows something but no species, before the
    hand moves on: the panel may still be drawing. *)

val menu_reads : int
(** 3: looks at a Pokémon's menu before its cursor and first row read: the first
    frame of the menu did not on mGBA (2026-11-25). *)

val start : walk
(** At the PC, nothing pressed. *)

val opening :
  booted:bool ->
  boot_looks:int ->
  message_seen:bool ->
  look ->
  walk * Pc_deposit_steps.press
(** The press for this look while {!Opening}: A at the PC, a message waited on
    then B, A on the PC list's top row and on WITHDRAW POKéMON; {!Browsing} the
    first box's slot 0 once WITHDRAW POKéMON is pressed. *)

val turning :
  presses:Pc_deposit_steps.press list ->
  box:int ->
  look ->
  walk * Pc_deposit_steps.press
(** The next press of a box change once the box screen shows. *)

val next_slot :
  scrolls:(int -> Pc_deposit_steps.press list option) -> box:int -> int -> moved
(** From this slot to the next in the walk, or at the box's last slot through
    the box title to the next box ([scrolls box]: the LEFTs or RIGHTs on the
    title from the [box]th box walked; [None]: no more boxes). *)

val on_box_screen : look -> bool
(** A box screen (one showing a Pokémon's data can read as the overworld). *)

val read_slot : box:int -> slot:int -> blank_looks:int -> look -> slot_read
(** What the hand's slot shows on this look. *)
