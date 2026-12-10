(** Which {!Chip_plan.move} chips the foe this turn, from the least HP the foe
    can have at the read ratio. A safe move (its [most] below that HP) while one
    is usable; else a risky one, whose knock-out chance is at most the plan's
    [ko_risk], while the battle's chances spent are below its [ko_budget]. Of
    these, the weakest that surely brings the foe to the policy's HP target
    ({!Foe_condition.hp_threshold}), else the strongest: the HP is read again at
    the next action menu. GamePilot's own: the fork has no catch policy. *)

val pick :
  Catch_state.policy ->
  Catch_state.t ->
  Chip_plan.t ->
  float ->
  Chip_plan.move option
(** [pick policy state plan foe_hp_ratio]: [None] when no move is safe or
    allowed risky, or each such one's member fainted or its move is out of PP or
    blocked. *)

val spent : Catch_state.policy -> Catch_state.t -> Catch_state.command -> float
(** The knock-out chance a command takes on: a chip plan move's from the least
    HP the foe can have at the state's read ratio, [0.0] for anything else. *)

val spend :
  log:(string -> unit) ->
  Catch_state.policy ->
  Catch_state.t ->
  Catch_state.command ->
  float ->
  float
(** [spend ~log policy state command so_far]: the battle's knock-out chances
    with the command's {!spent} added, logged when it adds any. *)
