(** The money farm's checkpoint plan: one [farm_money] event, whose goal comes
    from the run's options. *)

type t = {
  checkpoint_id : string;  (** The checkpoint's id. *)
  title : string;  (** Its title, for the guide and the watch page. *)
}
(** A plan. *)

val action : string
(** ["farm_money"], the only action a plan names. *)

val load : string -> (t, string) result
(** The plan file at that path; an error says what is wrong with it. *)

val decode : Yojson.Safe.t -> (t, string) result
(** {!load}'s reading of the file's JSON. *)
