(** A walk's ["wide_berth": true] ({!Sv_rules.Walk_args.t}'s [wide_berth]): on
    ["timed_sticks"] alone and with ["wild": "flee_and_go"], since the sticks
    left go on at once after a battle. *)

val lanes :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** Whether the walk gives ["lanes": true]. *)

val rim : where:string -> Json_field.obj -> lanes:bool -> (float, string) result
(** A walk's ["rim"]: [1.] for ["right"], [-1.] for ["left"], [0.] without. *)

val follow :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (Camera_aim.landmark option, string) result
(** The landmark a walk's ["follow"] names, [None] when it gives none. *)

val wide_berth :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** [false] when the walk gives no ["wide_berth"]; [where] prefixes its errors
    (["...args."]). *)

val no_dialog :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** [false] when the walk gives no ["no_dialog"]; as [wide_berth], only on timed
    sticks with ["wild": "flee_and_go"]. *)
