(** Shared reader for SV's vertical yellow-on-navy battle menus (action menu,
    move menu, and switch-in party list). *)

type layout = {
  id_prefix : string;
  slot_count : int;
  box_x : int;
  box_w : int;
  box_h : int;
  row_top_0 : int;
  row_pitch : int;
  navy_stddev_max : float;
  min_navy : int;
  unread_rows_need_steady : bool;
      (** A slot that reads neither yellow nor a row is let through only when it
          is dim (no channel over 125) and the selected row is a steady yellow
          (not fading in or flashing out). Without it, such slots are always let
          through (a 2-move list). *)
  require_slot_0 : bool;
      (** Slot 0 must read yellow or navy (never a dark, even row): the move
          menu's probe 0 sits on the floor above the action menu. *)
  dark_even_rows : bool;
      (** Also take any dark, even row (low channels, close together, little
          texture) as unselected, whatever its hue (rows over orange sand turn
          grey); not while the menu fades over a tinted floor, unless a row
          reads navy in hue. *)
}
(** Geometry and acceptance rules for one stacked yellow-on-navy menu. *)

val probes : layout -> picture:Wire.box -> Wire.probe_spec list
(** One [Box_color] probe per slot ([0 .. slot_count - 1]), named
    ["<id_prefix>.<slot>"]. *)

val id_of : layout -> int -> string
(** The probe id of [slot]'s box: ["<id_prefix>.<slot>"]. *)

val read : ?greyed:int list -> layout -> Effects.measurements -> int option
(** [Some slot] when one slot is yellow, [min_navy] others navy (or dark and
    even, with [dark_even_rows]), [slot 0] yellow or navy with [require_slot_0],
    the rest as [unread_rows_need_steady] says. [greyed]: slots whose move is
    out of PP; slot 0 among them may be merely dim and lightly textured. *)

val without_cursor : layout -> Effects.measurements -> greyed:int list -> bool
(** [true] when no row is yellow because the cursor sits on one of the [greyed]
    slots (their moves out of PP): each of those a row or merely dim and lightly
    textured, every other an unselected row (navy, or dark and even with
    [dark_even_rows]), and [slot 0] as {!read} asks. *)
