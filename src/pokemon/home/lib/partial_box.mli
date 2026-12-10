(** Moving part of a box between HOME's box and the game's, each Pokémon to the
    same slot: a box sync's deposit of a HOME box where some Pokémon show HOME's
    no-entry mark ({!No_entry_mark}: they cannot enter the game), and its
    return. Marked Pokémon never move; every error ends "; Pokémon HOME left
    open, unsaved". GamePilot's own; no C++ counterpart. *)

type area = {
  top : int;  (** first row, 0-based *)
  left : int;  (** first column *)
  bottom : int;  (** last row *)
  right : int;  (** last column *)
}
(** A rectangle of slots, the same in either box. *)

val areas : stay:Box_view.slot list -> move:Box_view.slot list -> area list
(** The rectangles that carry every slot of [move] and none of [stay] (slots
    compared by row and column), row by row; one holding no slot of [move] is
    left out. *)

val selection : area -> Wire.button list
(** From the area's top left: A, Right once per column after the first, Down
    once per row after the first, A. *)

type game_steps = {
  read_marks : unit -> (Box_view.slot list, string) result;
      (** The slots of HOME's box that show the no-entry mark, read steadily. *)
  read_occupied : Box_view.pane -> (Box_view.slot list, string) result;
      (** The pane's slots that hold a Pokémon, every slot read, steadily. *)
  find_cursor : Box_view.pane -> (Box_view.slot, string) result;
      (** The cursor's slot on the pane. *)
  walk : Wire.button list -> unit;  (** Press a route's D-pad presses. *)
  expect_cursor : Box_view.slot -> (unit, string) result;
      (** The cursor reads on the slot. *)
  select_area : area -> unit;
      (** From the area's top left, press its {!selection}: the area held. *)
  carry : Box_view.pane -> unit;
      (** Carry the held area from the pane to the other: Right 6 times from
          HOME's box, Left 6 times from the game's. *)
  drop : unit -> unit;  (** A: drop the held area. *)
  await_drop :
    from:Box_view.slot list -> into:Box_view.slot list -> Home_message.drop;
      (** After a drop, wait for [from] empty and [into] holding Pokémon, or
          HOME's message box. *)
  dismiss_message : unit -> bool;
      (** Press A on the message box; whether it is gone after it. *)
  expect_moved :
    from:Box_view.slot list ->
    into:Box_view.slot list ->
    string ->
    (unit, string) result;
      (** [from] reads empty and [into] holds Pokémon, or the message is the
          error. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What {!deposit} and {!return} read and do on the box screen. *)

val deposit :
  game_steps ->
  marks:Box_view.slot list ->
  home_box:int ->
  game_box:int ->
  (unit, string) result
(** Move every Pokémon of HOME's box not in [marks] to the same slot of the
    game's (empty) box, then, the cursor walked up to row 0 (the hovered
    Pokémon's name covers the slot above it), check only the marked ones stayed.
    An error with nothing pressed when every Pokémon is marked. *)

val deposited : game_steps -> (bool, string) result
(** Whether the two boxes on screen read as a deposit made: HOME's box holds
    only Pokémon that show the mark, none in a slot the game's box holds. *)

val return : game_steps -> home_box:int -> game_box:int -> (unit, string) result
(** Move every Pokémon of the game's box back to the same slot of HOME's, around
    the ones that stayed there (read again, not the marks), and check both boxes
    from row 0 as {!deposit} does. An error with nothing pressed when both boxes
    hold the same slot or the game's is empty. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** The console's steps ({!Box_pane}'s reads and presses): a read after 500 ms
    and again 300 ms later must agree, each within 2 s; a drop's checks within 2
    s. Needs {!No_entry_mark.probes} subscribed. *)
