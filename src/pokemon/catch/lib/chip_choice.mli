(** Which {!Catch_state.chip_move} chips the foe this turn. Safe moves only: the
    most a move can take (critical hit) is below the least HP the foe can have
    at the read ratio. Of these, the weakest that surely brings the foe to the
    policy's HP target ({!Foe_condition.hp_threshold}), else the strongest: the
    HP is read again at the next action menu. GamePilot's own: the fork has no
    catch policy. *)

val pick :
  Catch_state.policy ->
  Catch_state.t ->
  Catch_state.chip_plan ->
  float ->
  Catch_state.chip_move option
(** [pick policy state plan foe_hp_ratio]: [None] when no move is safe, or each
    safe one's member fainted or its move is out of PP or blocked. *)
