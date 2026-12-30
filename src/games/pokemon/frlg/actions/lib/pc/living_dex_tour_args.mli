(** Which boxes the living dex tour shows, as its two options spell them:
    comma-separated boxes and ranges in the order to show them
    (["5,6,7,8-10,4"]), or ["none"]. *)

val boxes_key : string
(** ["boxes"]: the boxes whose page is shown. *)

val per_slot_key : string
(** ["per_slot_view"]: the boxes whose Pokémon are shown one by one. *)

val default_boxes : string
(** All 14. *)

val default_per_slot : string
(** #1 to #150, the later species, then the Unown letters. *)

(** One item of [per_slot_view]. *)
type entry =
  | Box of int  (** The box's Pokémon. *)
  | Letters  (** ["unown"]: the letters in order, wherever they are kept. *)

val boxes : string -> (int list, string) result
(** Refuses anything but boxes 1 to 14, naming what it could not read. *)

val per_slot : string -> (entry list, string) result
(** As {!boxes}, with ["unown"]; refuses Box 3 and Boxes 13 and 14 too, which
    hold ACE's glitch Pokémon and code ({!Living_dex_plan.reserved_boxes}). *)
