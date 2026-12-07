(** Picking and throwing the best Poké Ball in the Bag on a poisoned shiny.
    GamePilot's own (not in the fork). Item names are matched as English text
    via {!Bag_items}. *)

val name : string
(** Sentinel ball name (["best-ball"]) carried by
    [Catch_state.policy.first_ball_on_other_status] so {!Battle_catch_steps}
    routes the throw through {!throw_on_console}. *)

val order : string list
(** Poké Ball slugs in descending catch-rate preference: Master, Ultra, Great,
    Poké, Luxury, Premier. *)

val pick : string list -> string option
(** The highest-ranked slug in {!order} present among the Poké Balls pocket's
    display names, or [None] when none match. *)

val for_policy :
  Pokemon_catch.Catch_state.policy -> Pokemon_catch.Catch_state.policy
(** Enables throwing the best ball first when the foe already has
    [Other_status]. *)

val throw_on_console : log:(string -> unit) -> unit -> bool
(** From the battle action menu: opens the Bag's Poké Balls pocket, selects
    {!pick} and throws it. Returns [false] (after closing the Bag) if no ranked
    ball is read or a menu step fails. *)
