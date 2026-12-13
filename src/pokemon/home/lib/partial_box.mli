(** Moving part of a box between HOME's box and the game's, each Pokémon to the
    same slot: a box sync's deposit of a HOME box where some Pokémon show a
    no-entry badge ({!No_entry_mark}: they cannot enter the game), and its
    return. Marked Pokémon never move. A group HOME refuses goes again one
    Pokémon at a time ({!Group_move}), and one HOME refuses alone stays in HOME
    like a marked one, in the checks and on the return. Every error ends ";
    Pokémon HOME left open, unsaved". GamePilot's own; no C++ counterpart. *)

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
      (** The slots of HOME's box that show a no-entry badge, read steadily. *)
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
  cancel_hold : unit -> unit;
      (** Press B: HOME puts the held group back in its slots. *)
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

type deposit_outcome = {
  entered : Box_view.slot list;  (** Now in the same slots of the game's box. *)
  marked : Box_view.slot list;  (** Stayed: they show a no-entry badge. *)
  refused : Box_view.slot list;  (** Stayed: no badge, HOME refused each. *)
}
(** What a deposit did with each Pokémon of HOME's box, by its slot there. *)

val deposit :
  game_steps ->
  marks:Box_view.slot list ->
  home_box:int ->
  game_box:int ->
  (deposit_outcome, string) result
(** Move every Pokémon of HOME's box not in [marks] to the same slot of the
    game's (empty) box, then check from row 0 that only the marked ones and
    those HOME refused (logged by slot) stayed. An error when every Pokémon is
    marked (nothing pressed) or refused. *)

val deposit_refused_box :
  game_steps -> home_box:int -> game_box:int -> (deposit_outcome, string) result
(** After HOME refused a whole box, its refusal showing: put the box back
    ({!Group_move.put_back}), move each Pokémon alone and check as {!deposit}
    does. *)

val deposited : game_steps -> (bool, string) result
(** Whether the two boxes on screen read as a deposit made: HOME's box holds
    only Pokémon that show the mark, none in a slot the game's box holds. *)

val return : game_steps -> home_box:int -> game_box:int -> (unit, string) result
(** Move every Pokémon of the game's box back to the same slot of HOME's, around
    the ones that stayed there (read again, not the marks: marked or refused),
    and check both boxes from row 0 as {!deposit} does. An error with nothing
    pressed when both boxes hold the same slot or the game's is empty. *)
