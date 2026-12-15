(** A walk's ["wide_berth": true] ({!Sv_rules.Walk_args.t}'s [wide_berth]): on
    ["timed_sticks"] alone and with ["wild": "flee_and_go"], since the sticks
    left go on at once after a battle. *)

val wide_berth :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** [false] when the walk gives no ["wide_berth"]; [where] prefixes its errors
    (["...args."]). *)
