(** The game's {!Tm_teach.game_steps}, and ["teach_move"] as a plan handler. The
    TM case is {!Tm_case}'s; the member's moves are read on its summary
    ({!Summary_moves.read_known}); the party menu's prompts, the list to forget
    from and the member's choice are the Rare Candy's ({!Rare_candy_steps}),
    with the TM case where they end. Needs {!Menu_input.probes},
    {!Rare_candy_steps.probes} and {!Tm_case.probes} subscribed. *)

val make : log:(string -> unit) -> moves:Tm_teach.moves -> Tm_teach.game_steps
(** The steps, the TM case's rows read against [moves]' names. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** ["teach_move"]'s handler ({!Tm_teach.decode}): the member found in the
    reckoned party ({!Party_roster}), the item's move found in the text data,
    then {!Tm_teach.run}. *)
