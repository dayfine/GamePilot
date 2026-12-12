(** Whether a team of Pokémon sits in a row of HOME's box: the species read in
    each slot ({!Icon_match}) against the expected team, as a set (the order is
    free; a species listed twice must be there twice). GamePilot's own; a slot
    that reads empty or unknown, or a species the team does not list, is an
    extra, and each member no slot holds is missing. *)

type member = {
  species : string;  (** its name, for the report, e.g. ["Skeledirge"] *)
  national_dex : int;  (** 1 to {!Icon_templates.last_national_dex} *)
}
(** One Pokémon the team expects. *)

type team = member list
(** The expected team, in the order its file lists it. *)

val of_json : Yojson.Safe.t -> (team, string) result
(** A team file:
    [{"format": "gamepilot-home-team/1", "members": [{"species",
     "national_dex"}, ...]}], other fields (its source) ignored; an error for
    another format, no members or a National Dex number out of range. *)

type slot_reading = {
  slot : int;  (** 1 to 30, row by row *)
  reading : Icon_match.reading;  (** what the slot holds *)
}
(** One read slot. *)

type verdict = {
  slots : slot_reading list;  (** every read slot, in the order read *)
  missing : member list;  (** members no slot holds, in the team's order *)
  extra : slot_reading list;
      (** slots that hold none of the team's members: empty, unknown, another
          species or one copy too many *)
}
(** The team against what its slots read. *)

val check : team -> slot_reading list -> verdict
(** Match each slot's species to a member not yet matched. *)

val holds : verdict -> bool
(** No member is missing and no slot is extra. *)

val report : team -> verdict -> string list
(** One line per slot ("slot 1: Skeledirge (#0911 0.952, +0.310)"), then the
    missing members and the extra slots when there are any. *)
