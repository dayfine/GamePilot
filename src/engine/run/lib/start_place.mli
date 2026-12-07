(** Checks the checkpoint's declared start before the first event, moving the
    player there through {!Game.Make.t.move_to_start} when they are read
    elsewhere. *)

open Engine_plan

(** The start check over the game's rules. *)
module Make (T : Engine_rules.GAME_RULES) (Raw : Plan.RAW) : sig
  val ensure :
    ?require_known:bool ->
    say:(Log_line.Make(T).t -> unit) ->
    Game.Make(T)(Raw).t ->
    Plan.Make(T)(Raw).checkpoint ->
    (unit, Failure.Make(T).t) result
  (** Ensures the player is at [checkpoint.start]. When read elsewhere, calls
      [game.move_to_start] if present and re-checks; fails with
      [event_id = "start"] if the move fails or the start still does not match.
      An unknown position passes unless [require_known] is [true]. *)
end
