(** The menu X opens on the ship: which of its pages shows, and where the hand
    is. The party's cards beside it are {!Party_cards}'s. *)

(** A page of the menu. *)
type page =
  | Main  (** The list of 道具, 恢復技能 and the rest. *)
  | Recovery  (** 恢復技能: healers, their skills, the skill's targets. *)
  | Formation  (** 編組隊伍: members change places. *)
  | Items  (** 道具: the bag, and an item's targets. *)

type t = {
  page : page option;  (** [None] outside the menu or while a page changes. *)
  main_row : int option;
      (** The hand's row in the main list, 0 at the top; only on [Main]. *)
  healer : Character.t option;
      (** Which of the party has their skills listed. *)
  on_first_skill : bool;
      (** The recovery page's hand is on the healer's first skill. *)
  card_hands : Party_place.t list;
      (** The cards a hand is on: the targets, or the formation's cursor. *)
  healing_tab : bool;  (** The bag shows its tab of healing items. *)
  item_row : int option;  (** The hand's row in the bag's list, 0 at the top. *)
}
(** The menu on one frame. *)

val items_row : int
(** 道具's row in the main list. *)

val recovery_row : int
(** 恢復技能's row in the main list. *)

val probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The title, the heading and the hands. *)

val read : party:Character.t list -> Effects.measurements -> t
(** The menu on this frame. *)

val item_probes : picture:Wire.box -> Wire.probe_spec list
(** The names in the bag's list, 19 lines of text (about a second): subscribe
    them only for a read, with {!probes}. *)

val item_rows : Effects.measurements -> (Healing_item.t * int) list
(** The rows of the {!Healing_item} items on the bag's healing tab, 0 at the
    top; an item the party has none of is not in it, nor is its larger kind.
    Empty on any other page or tab. *)
