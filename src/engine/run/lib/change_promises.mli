(** Which promises of a change a run could have made: the events that ran and
    those skipped, by what they do, and the game's answer to whether each can
    make a promise ({!Engine_rules.GAME_RULES.can_change}). A promise of a
    change passes when an event able to make it was skipped and none that can
    ran: the flags that skipped it say the save already holds it. A walk or a
    Fly that always runs does not count (dex_evolutions 07, console B
    2026-11-30); an evolution that ran does. *)

module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) : sig
  module Plan : module type of Engine_plan.Plan.Make (T) (Raw)

  type progress
  (** The events of a run so far, ran or skipped. *)

  val nothing_yet : progress
  (** Before the first event. *)

  val after : Plan.event -> progress -> [ `Ran | `Skipped ] -> progress
  (** [progress] with the event, as it ended. *)

  val settle :
    progress ->
    Engine_postcondition.Postcondition.result ->
    Engine_postcondition.Postcondition.result
  (** The result, passed when it is a promise of a change that no event able to
      make it ran, and one such was skipped; as it was otherwise. *)
end
