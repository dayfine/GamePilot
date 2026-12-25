(** Moves a menu's cursor by reading where it is, never by counting presses:
    FireRed keeps the Start menu's row and the party's slot from the last time
    they were open, and a tap the game is not yet taking (a menu still sliding
    or fading in) is lost. A is pressed only when the target reads selected.
    Menus with no cursor reader (a Mart's list, the fly map) still count their
    presses where they are pressed. *)

type column
(** A menu's rows and the reader of the selected one; DOWN moves to a higher
    row. *)

val start_menu : column
(** {!Frlg_readers.Start_menu.cursor_row}: rows from 0 at the top. *)

val party : column
(** {!Frlg_readers.Party_menu.selected_slot}: slots from 1. *)

val member_menu : column
(** {!Frlg_readers.Member_menu.cursor_row}: rows from 0 (SUMMARY). *)

val confirm_ms : int
(** Between the A (or START) presses of {!choose} and {!open_start_menu_row}
    while the next screen does not show: 1000 ms. *)

val max_confirms : int
(** Those presses at most: 3. {!open_start_menu} may add one, to open a menu
    that closed again. *)

val move_to : code:string -> column -> int -> unit
(** Taps until the menu reads the cursor on this row. Fails as [code] when the
    menu does not show or the cursor stays off the row. *)

val choose :
  code:string -> column -> int -> taken:(Effects.measurements -> bool) -> unit
(** {!move_to}, then A until [taken] holds (the screen the row opens). Fails as
    [code]. *)

val open_start_menu : unit -> unit
(** START until the Start menu shows, a late picture waited for after the last
    press. A menu that took more than one START is watched, since START closes
    it too: one that shuts and stays shut is opened again with one more START.
    Fails as [no_start_menu]. *)

val start_menu_taken : Effects.measurements -> bool
(** The menu closed, or a text box shows: the row's A was taken. *)

val start_menu_has_party : unit -> bool
(** On the open Start menu: it has a POKéMON row, its top row not BAG (a save
    before the first Pokémon). *)

val choose_start_menu_row : int -> unit
(** On the open Start menu, {!choose} the full menu's row, moved by the top
    row's name as {!open_start_menu_row} does. Fails as [no_start_menu]. *)

val open_start_menu_row : int -> unit
(** START until the Start menu shows, then {!choose} the full menu's row, moved
    by the top row's name (RETIRE, or no POKéDEX or POKéMON yet), until the menu
    closes or a text box shows. Fails as [no_start_menu]. *)
