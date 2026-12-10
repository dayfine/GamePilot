(** The partner's own move slots in an SV double battle ({!Double_turn}): the
    left battler keeps the shared script's moves and refusals. GamePilot's own:
    the fork's doubles mash A. *)

val wrap :
  turn:Double_turn.t ->
  partner_moves:int list ->
  moves:int list ->
  unit Pokemon_battle.Battle.game_steps ->
  unit Pokemon_battle.Battle.game_steps
(** At the partner's menu, [partner_moves] then the left battler's [moves] in
    order, past those the game refused the partner before; every one refused
    fails the battle ([Not_done]) rather than strike the left battler's. *)
