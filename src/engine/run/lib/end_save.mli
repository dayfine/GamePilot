(** A passing checkpoint's end saved in the game, by the run that reached it
    ({!Runner.Make.run}'s [save_end]): each checkpoint runs in its own daemon,
    so the save is made while that run still holds the console. What the save
    does is the game's ([Game.Make.t]'s [save]), and so is where the fork saves
    instead: each game's handler says so. *)

val save_failed_code : string
(** ["save_failed"]: the cause of a run whose end save failed. *)

(** The end save over the game's rules. *)
module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) : sig
  val run :
    say:(Log_line.Make(T).t -> unit) ->
    Game.Make(T)(Raw).t ->
    Engine_plan.Plan.Make(T)(Raw).checkpoint ->
    (unit, Failure.Make(T).t) result
  (** The game's [save], logged as ["[Run] <checkpoint>: saving its end"] then
      [": end saved"]. A save that fails fails the run at ["save"] (after the
      last event) with the cause {!save_failed_code}, the game's cause in its
      detail (its code dropped when it is already [save_failed]) and its
      [repeats] kept, logged as [": end not saved: <reason>"]. *)
end
