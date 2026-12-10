(** The party menu's look at a console save's last full party read, kept with
    the members read then ([<key>.party_look.json] beside the save's census,
    {!Census_cache}). A later pre-flight whose party menu looks the same takes
    the members from it and opens no summary. Unlike {!Party_cache} it outlives
    failed and repeated runs: the look itself is the check, except for moves,
    which the menu does not show, so it is dropped before any run of a plan
    whose move changes would not show ({!Frlg_checkpoints.Party_effects}).
    GamePilot's own. *)

type t = {
  look : Frlg_readers.Party_menu_text.t;  (** The menu at the read. *)
  party : Party_cache.t;  (** Every member read then, and the run. *)
}
(** A kept look: the menu and the members it stands for. *)

val to_json : t -> Yojson.Safe.t
(** [{"look": [...], "party": {...}}] ({!Party_cache.to_json}). *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** {!to_json}'s inverse; [where] prefixes errors. *)

val store : ?dir:string -> Census_cache.save -> t -> (unit, string) result
(** Keeps the look for the save; [dir] is the census folder. *)

val load : ?dir:string -> Census_cache.save -> (t option, string) result
(** The save's kept look; [None] when there is none. *)

val drop : ?dir:string -> Census_cache.save -> (unit, string) result
(** Forgets the save's look. *)
