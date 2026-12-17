(** Decodes a walk's ["goal"] object ({!Sv_rules.Goal_route}): plane points,
    landmarks, hazards and optional approach. [from] defaults to [[0, 0]]
    heading 0 and [within] to 1. *)

val walk_goal :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  (Sv_rules.Goal_route.t option, string) result
(** The ["goal"] object, needing ["wild": "flee_and_go"]; [None] without one. *)
