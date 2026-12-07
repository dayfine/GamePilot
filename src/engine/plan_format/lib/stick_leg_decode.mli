(** How plans write a list of timed stick legs. *)

val leg :
  where:string ->
  int ->
  Yojson.Safe.t ->
  (Engine_rules.Stick_leg.t, string) result
(** Reads one leg, [[angle degrees, walk ms]], the [i]th of [legs]. *)

val legs :
  where:string ->
  Json_field.obj ->
  (Engine_rules.Stick_leg.t list, string) result
(** Reads [legs] as a list of angle and duration pairs: degrees (a whole or a
    decimal number) and milliseconds (a whole number). *)
