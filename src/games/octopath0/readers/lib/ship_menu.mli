(** The menu X opens on the ship: which of its pages shows, and where the hand
    is. The party's cards beside it are {!Party_cards}'s. *)

(** A page the farm uses. *)
type page =
  | Main  (** The list of 道具, 恢復技能 and the rest. *)
  | Recovery  (** 恢復技能: healers, their skills, the skill's targets. *)
  | Formation  (** 編組隊伍: members change places. *)

type t = {
  page : page option;  (** [None] outside the menu or while a page changes. *)
  main_row : int option;
      (** The hand's row in the main list, 0 at the top; only on [Main]. *)
  healer : Party_member.t option;
      (** Whose skills the recovery page lists: [Healer] or [Reviver]. *)
  on_first_skill : bool;
      (** The recovery page's hand is on the healer's first skill. *)
  card_hands : Party_member.place list;
      (** The cards a hand is on: the targets, or the formation's cursor. *)
}
(** The menu on one frame. *)

val recovery_row : int
(** 恢復技能's row in the main list. *)

val probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The titles, the hands and the healer's name. *)

val read : Effects.measurements -> t
(** The menu on this frame. *)
