(** A walk's ["dodge_pokemon": true] ({!Sv_rules.Walk_args.t}'s
    [dodge_pokemon]): on ["timed_sticks"] alone and with
    ["wild": "flee_and_go"], since the sticks left go on at once after a battle.
*)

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

val dodge_pokemon :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** [false] when the walk gives no ["dodge_pokemon"]; [where] prefixes its
    errors (["...args."]). *)

val no_dialog :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (bool, string) result
(** [false] when the walk gives no ["no_dialog"]; as [dodge_pokemon], only on
    timed sticks with ["wild": "flee_and_go"]. *)

val arrive_x_px :
  where:string ->
  Json_field.obj ->
  follow:Camera_aim.landmark option ->
  (int option, string) result
(** [None] when the walk gives no ["arrive_x_px"]; only with ["follow"]. *)

val corridor :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (Sv_rules.Walk_args.corridor_surface option, string) result
(** [None] when the walk gives no ["corridor"]; accepts ["grass"],
    ["rock_trail"], or ["cave_stone"] on timed sticks with
    ["wild": "flee_and_go"]. *)
