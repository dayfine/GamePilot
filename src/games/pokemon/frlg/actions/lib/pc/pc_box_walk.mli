(** The PC's box walk that the withdraw ({!Pc_withdraw_steps}) runs: the
    opening, from the overworld facing a Pokémon Center's PC to WITHDRAW
    POKéMON's box screen, and the hand's walk over a box's 30 slots, row by row,
    and on to the next box. Pure. Between boxes it scrolls the box title with
    LEFT or RIGHT, which work in any Button Mode, where the fork's box change
    (PokemonFRLG_BoxOrganization.cpp) presses R or L, which assumes LR mode; it
    keeps the fork's timing of each box over. *)

(** What a PC step presses: [A], [B], [Up], [Down], [Left], [Right], [Box_title]
    (START), [Box_left]/[Box_right] (title scroll), [Wait], [Done], or [Fail]
    with a reason. *)
type press =
  | A
  | B
  | Up
  | Down
  | Left
  | Right
  | Box_title
  | Box_left
  | Box_right
  | Wait
  | Done
  | Fail of string

type boot = { booted : bool; boot_looks : int; message_seen : bool }
(** Shared PC boot state: [booted] after A, [boot_looks] overworld looks since,
    and [message_seen] after one greeting look. *)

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
  | Opening of boot
      (** At the PC, on the way to WITHDRAW POKéMON's box screen. *)
  | Browsing of { box : int; slot : int; blank_looks : int }
      (** The hand on this slot of the walk (0..29) in the [box]th box walked
          (0: the one the PC opened on). *)
  | Turning of { presses : press list; box : int }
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
  | Moved of walk * press
      (** The next slot, or the first press toward the next box. *)
  | Out_of_boxes  (** The last slot of the last box to walk. *)

val pc_list_tops : string list
(** ["SOMEONE'S PC"; "BILL'S PC"]. *)

val boot_reads : int
(** 4 looks at the overworld after A at the PC before failing. *)

val boot_start : boot
(** At the PC, nothing pressed. *)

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
(** 3: looks at a Pokémon's menu before its cursor and first row read: its first
    frame may not. *)

val start : walk
(** At the PC, nothing pressed. *)

val open_storage :
  row:int ->
  label:string ->
  ?fail_before:string ->
  ?mismatch:press ->
  boot ->
  Frlg_readers.Pc_screen.view ->
  string option ->
  [ `Chosen | `Step of boot * press | `Outside ]
(** One opening step across overworld, greeting, PC list and storage menu toward
    [row] with English [label]; omitting [fail_before] waits once on a returned
    overworld then re-presses A. *)

val opening : boot -> look -> walk * press
(** {!open_storage} toward WITHDRAW POKéMON; {!Browsing} slot 0 once chosen. *)

val leave_step :
  overworld_seen:bool -> Frlg_readers.Pc_screen.screen -> bool * press
(** B through menus until the overworld reads twice in a row ([Done]). *)

val settle_grid_step :
  last:bool list option ->
  looks:int ->
  bool list option ->
  [ `Settled of bool list option | `Again of bool list option * int ]
(** Two matching grid reads in a row, or [None] after 6 looks. *)

val settle_grid : (unit -> bool list option) -> bool list option
(** Polls [read] with {!settle_grid_step} until settled. *)

val turning : presses:press list -> box:int -> look -> walk * press
(** The next press of a box change once the box screen shows. *)

val next_slot : scrolls:(int -> press list option) -> box:int -> int -> moved
(** From this slot to the next in the walk, or at the box's last slot through
    the box title to the next box ([scrolls box]: the LEFTs or RIGHTs on the
    title from the [box]th box walked; [None]: no more boxes). *)

val on_box_screen : look -> bool
(** A box screen (one showing a Pokémon's data can read as the overworld, one
    with the Savanna wallpaper as DEPOSIT's box chooser). *)

val read_slot : box:int -> slot:int -> blank_looks:int -> look -> slot_read
(** What the hand's slot shows on this look. *)
