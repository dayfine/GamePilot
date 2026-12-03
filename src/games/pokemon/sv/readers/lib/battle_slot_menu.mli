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
  require_all_rows : bool;
  require_slot_0 : bool;
}
(** Geometry and acceptance rules for one stacked yellow-on-navy menu. *)

val probes : layout -> picture:Wire.box -> Wire.probe_spec list
(** One [Box_color] probe per slot ([0 .. slot_count - 1]), named
    ["<id_prefix>.<slot>"]. *)

val read : layout -> Effects.measurements -> int option
(** [Some slot] when exactly one slot is bright yellow, at least [min_navy]
    other slots are dark navy, [slot 0] is yellow or navy when [require_slot_0],
    and every slot matches when [require_all_rows]. *)
