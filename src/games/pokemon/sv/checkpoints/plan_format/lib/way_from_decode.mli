(** A walk's ["way_from"], the route whose places lead it:
    [{ "route": "station-2-to-3" }]. GamePilot's own. *)

val path :
  where:string ->
  (string * Yojson.Safe.t) list ->
  (Sv_rules.Walk_args.path, string) result
(** From the walk's fields. A route's name is that of its folder. *)

val check :
  where:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (unit, string) result
(** Refuses such a path but on foot, with [Flee_and_go] and no end. *)
