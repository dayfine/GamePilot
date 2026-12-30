(** Where the party is outside battles and menus: at sea, or at one of the
    octopus cave's landmarks. *)

type t = {
  at_sea : bool;
      (** The ship sails: the round sea map shows at the bottom right. *)
  can_land : bool;  (** 登陸 shows: A lands on the island. *)
  boat : bool;  (** The boat shows at the cave's landing. *)
  octopus_lookout : bool;
      (** The party stands before the octopus, where a battle leaves it. *)
}
(** The places one frame shows. *)

val probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The sea map and the landmarks. *)

val read : Effects.measurements -> t
(** The places this frame shows; all false in a battle or a menu. *)
