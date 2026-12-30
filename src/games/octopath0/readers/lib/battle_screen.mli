(** One frame of a battle: everything the fight decides on, read together. *)

type t = {
  cursor : Battle_cursor.t option;
  panel : Battle_panel.t option;
  ally : Party_place.t option;
      (** The member the hand is on while an ally is chosen. *)
  words : Battle_words.t;
}
(** One frame of a battle. *)

val probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The probes of every reader above. *)

val read : party:Character.t list -> Effects.measurements -> t
(** The battle on this frame. *)
