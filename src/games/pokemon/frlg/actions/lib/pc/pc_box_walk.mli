(** The PC's box walk that the withdraw ({!Pc_withdraw_steps}) runs: the
    opening, from the overworld facing a Pokémon Center's PC to WITHDRAW
    POKéMON's box screen, and the hand's walk over a box's 30 slots and on to
    the next box. Pure. Moved out of {!Pc_withdraw_steps} unchanged in
    behaviour; the walk itself is described there. *)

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

val read_slot : box:int -> slot:int -> blank_looks:int -> look -> slot_read
(** What the hand's slot shows on this look. *)
