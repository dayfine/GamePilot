(** A walk's ["dodge_pokemon": true] ({!Sv_rules.Walk_args.t}'s
    [dodge_pokemon]): on ["timed_sticks"] alone and with
    ["wild": "flee_and_go"], since the sticks left go on at once after a battle.
*)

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
