(** The party a console's save holds, as far as it is known: the members read at
    a pre-flight, carried through each passed and saved checkpoint by what its
    plan did to them ({!Frlg_checkpoints.Party_effects}), kept beside the save's
    census ({!Census_cache}, [<key>.party.json]). A later read of the same save
    takes the known members from it and reads only the rest; the party menu's
    member count is the check. GamePilot's own. *)

type t = {
  run : string;  (** The run folder whose read or pass the members are of. *)
  members : Room_policy.member list;  (** Slots 1 to N, every one known. *)
}
(** The save's party as known: its first members, and the run they are of. *)

val of_read : run:string -> Room_policy.member list -> t
(** The members of a read, up to the first whose species, level or moves did not
    read. *)

val to_json : t -> Yojson.Safe.t
(** [{"run": ..., "members": [{"slot", "species", "level", "moves"}]}]. *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** {!to_json}'s inverse; [where] prefixes errors. *)

val store : ?dir:string -> Census_cache.save -> t -> (unit, string) result
(** Keeps the party for the save; [dir] is the census folder. *)

val drop : ?dir:string -> Census_cache.save -> (unit, string) result
(** Forgets the save's party: a run changed it in a way not accounted for. *)

val fresh : ?dir:string -> Census_cache.save -> (t option, string) result
(** The save's kept party when it was kept after the save's last pass; [None]
    when there is none or it is older. *)

val after_pass :
  options:Run_options.t -> Pokemon_engine.Plan.t -> run:string -> t -> t
(** The party after the plan passed in run [run]. *)

(** How a read uses the kept party, given the member count the party menu shows.
*)
type use =
  | All_kept of Room_policy.member list  (** Every member is known. *)
  | Read_after of Room_policy.member list
      (** These are known: read the members after them. *)
  | Read_all of string  (** Read every member, for this reason. *)

val use : t -> count:int -> use
(** [Read_all] when nothing is known or the party shows fewer members than are
    known (it changed in a way not accounted for). *)

val describe : t -> string
(** ["slots 1-5 from the cache (run <run>)"]. *)
