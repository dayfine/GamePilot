(** How plans write a list of timed stick legs. *)

val legs :
  where:string ->
  Json_field.obj ->
  (Engine_rules.Stick_leg.t list, string) result
(** Reads [legs] as a list of angle and duration pairs. *)
