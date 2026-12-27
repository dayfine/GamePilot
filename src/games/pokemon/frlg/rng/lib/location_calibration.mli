(** What one press sequence has learned at one location on one console, apart
    from its console-wide values. GamePilot's own (the fork keeps one set).

    Sweet Scent's in-game wait lands tens of advances apart from one map to
    another (outdoor routes near -11, Victory Road 2F near -22), so the ["wild"]
    sequence keeps these per encounter table location
    ({!Switch_calibration_entry}). The CSF offset and the landing record go with
    the in-game offset: both are the fractional frame of the same wait. *)

type t = {
  ingame_offset : int option;
      (** The location's own in-game offset; [None]: it has learned none, and
          {!Switch_calibration_entry.ingame_offset} says which one applies. *)
  csf_offset : float option;
      (** The CSF offset the rolling calibration left here; [None]: none. *)
  miss_history : Rng_miss_history.t;
      (** The misses the rolling calibration last averaged over here. *)
  landing_parity : Landing_parity.t option;
      (** The parity misses here keep landing on ({!Landing_parity}). *)
  excluded_targets : Excluded_targets.t;
      (** The targets misses here said to avoid, so the next run picks another.
      *)
}
(** One location's calibration for one sequence. *)

val empty : t
(** Nothing learned. *)

val is_empty : t -> bool
(** Whether [t] has learned nothing (it is then left out of the file). *)

val to_json : t -> Yojson.Safe.t
(** An object of the optional fields ["ingame_offset"], ["csf_offset"],
    ["miss_history"], ["landing_parity"] and ["excluded_targets"] (each its
    module's [to_json]), each written when it has a value. *)

val of_json : ctx:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s object; [ctx] names it in errors. *)

type map = ((Press_sequence.t * string) * t) list
(** Each sequence's calibration by location. *)

val map_to_json : map -> Yojson.Safe.t
(** [{"wild": {"victory_road_2f": {"ingame_offset": -22}}}]: by sequence name
    ({!Press_sequence.all} order), then location, each {!to_json}. *)

val map_of_json : ctx:string -> Yojson.Safe.t -> (map, string) result
(** Decodes {!map_to_json}'s object, leaving empty locations out; [ctx] names it
    in errors. *)
