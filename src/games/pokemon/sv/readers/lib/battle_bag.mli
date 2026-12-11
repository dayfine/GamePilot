(** Reader: the Bag opened from a battle's action menu, as an item is used from
    it: the list's highlighted row, and the Use/Cancel box an A on an item opens
    beside its row. GamePilot's own: the fork's SV battles never open the Bag
    (Inference/PokemonSV_BagDetector.cpp reads the overworld Bag's blue header).
    Colours only, so any language. *)

(** What the Bag shows. *)
type t =
  | Closed  (** no Bag header *)
  | List of int option
      (** the Bag's list, its highlighted row (from 0) when exactly one reads
          lit *)
  | Use_box of int  (** the Use/Cancel box beside this row, cursor on Use *)

val rows : int
(** Rows read: 6. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The header's [core.color_stats@1] ([sv.battle_bag.header]), and each row's
    bar, Use line and Cancel line as [core.color_count@1] shares
    ([sv.battle_bag.row<i>], [.use<i>], [.cancel<i>]). *)

val read : Effects.measurements -> t
(** The Bag as above. *)

val row : Effects.measurements -> int option
(** The list's highlighted row: [Some] only for [List (Some r)]. *)

val use_box : Effects.measurements -> int option
(** The row whose Use box shows with the cursor on Use. *)

val bar_share : Effects.measurements -> int -> float
(** Row [i]'s bar share (0 when unread), for headroom reports. *)

val use_share : Effects.measurements -> int -> float
(** Row [i]'s Use line yellow share. *)

val cancel_share : Effects.measurements -> int -> float
(** Row [i]'s Cancel line light share. *)

val header_mean : Effects.measurements -> Wire.rgb option
(** The header's mean colour, for headroom reports. *)

val lit : float
(** Every share's limit: 0.5. *)

val party_rows : int
(** Party column rows read: 6. *)

val party_cursor_probes : picture:Wire.box -> Wire.probe_spec list
(** The party column's cursor arrow, one [core.color_count@1] lime share per row
    ([sv.battle_bag.party<i>]): the column left of the list, where an item's Use
    asks which Pokémon it goes on. Not part of {!probes}: a battle subscribes
    them only when it reads where a potion goes. *)

val party_cursor : Effects.measurements -> int option
(** The party row (from 0, battle order: a double's left battler, then its
    partner, then the rest) the column's cursor is on: [Some] only while the
    Bag's header shows and exactly one row's arrow reads lit. *)

val party_share : Effects.measurements -> int -> float
(** Row [i]'s arrow lime share, for headroom reports. *)
