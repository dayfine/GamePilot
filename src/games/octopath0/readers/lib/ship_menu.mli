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
      (** Which of the cast's [healers] has their skills listed. *)
  on_first_skill : bool;
      (** The recovery page's hand is on the healer's first skill. *)
  card_hands : Party_place.t list;
      (** The cards a hand is on: the targets, or the formation's cursor. *)
  healing_tab : bool;  (** The bag shows its tab of healing items. *)
  item_row : int option;  (** The hand's row in the bag's list, 0 at the top. *)
  item_rows : (Healing_item.t * int) list;
      (** The rows of the {!Healing_item} items; an item's is its larger kind's
          when the small ones are used up. *)
}
(** The menu on one frame. *)

val items_row : int
(** 道具's row in the main list. *)

val recovery_row : int
(** 恢復技能's row in the main list. *)

val probes :
  cast:Party_cast.t ->
  names:Screen_template.names ->
  picture:Wire.box ->
  Wire.probe_spec list
(** The titles, the hands and the healer's name. *)

val read : cast:Party_cast.t -> Effects.measurements -> t
(** The menu on this frame. *)
