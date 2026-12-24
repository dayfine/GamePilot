(** ["evolve_tyrogue"], the plan handler of {!Tyrogue_evolution}, on the game's
    screens: the summary's star, level, nature and stats, Rare Candies
    ({!Rare_candy}), and vitamins from the bag ({!Party_actions.use_item}).
    GamePilot's own. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  (string * Pokemon_engine.Game.game_action) list
(** ["evolve_tyrogue"]: the member its args name ({!Action_args.member}) in the
    reckoned party, which then holds a Hitmontop. Two Tyrogues in the party fail
    as [two_tyrogues]: either may be the one to keep. *)
