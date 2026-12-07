(** Sword and Shield: beat a gym leader from the tunnel before the pitch. The
    player walks north out onto the pitch, which starts the leader's scene; A
    then clears the scene, the gym battle, the badge and what the lobby hands
    over, until control returns. New code, no fork counterpart. *)

type game_steps = {
  walk : Swsh_rules.walk -> (unit, Engine_run.Failure.cause) result;
      (** Walk as a plan's [walk] event does. *)
  mash_until_overworld : int -> (unit, Engine_run.Failure.cause) result;
      (** Mash A, never B, until control returns, within that many ms. *)
}
(** What the battle reads and does in the game. *)

val action_name : string
(** ["gym_leader_battle"]. *)

val default_walk_ms : int
(** How long the walk in holds the stick unless [walk_ms] says otherwise. *)

val walk_in : int -> Swsh_rules.walk
(** North for that many ms, the whole time: the scene takes the camera mid-walk,
    so the walk has no stall check and no endpoint. A plan writes it as
    [legs [[0, ms]]], [end "done"], [stall_check false]. *)

val run :
  game_steps ->
  walk_ms:int ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Walks in for [walk_ms], then mashes A for up to [timeout_ms]. *)

val action :
  game_steps -> 'a -> Json_field.obj -> (unit, Engine_run.Failure.cause) result
(** The plan's game action: [timeout_ms] and an optional [walk_ms] from its
    args. *)
