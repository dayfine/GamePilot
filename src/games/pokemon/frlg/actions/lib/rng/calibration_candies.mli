(** The run option and plan argument [max_rare_candies]: how many Rare Candies a
    Switch calibration may use on one miss ({!Rng_candy_refinement}), the fork's
    MAX_RARE_CANDIES (default 0, at most 50). *)

val key : string
(** ["max_rare_candies"]. *)

val most : int
(** [50], the fork's maximum. *)

val declared : Run_options.declared
(** The option as a program declares it. *)

val read :
  where:string ->
  options:Run_options.t ->
  Json_field.obj ->
  (int, string) result
(** The option when given, else the plan's argument, else 0. *)

val of_args : options:Run_options.t -> Json_field.obj -> int
(** {!read}, 0 when it does not read (the pre-flight's count). *)
