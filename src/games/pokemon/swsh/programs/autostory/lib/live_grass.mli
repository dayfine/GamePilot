(** {!Grass_battles} on the console: legs raced against the screen leaving the
    overworld, battles won by mashing A. A stop counts only when the battle menu
    follows it. *)

val action :
  Mash_control.game_steps ->
  'a ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [grass_battles] game action. *)
