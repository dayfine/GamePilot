(** The partner's own move slots in an SV double battle ({!Double_turn}): the
    left battler keeps the shared script's moves and refusals. GamePilot's own:
    the fork's doubles mash A. *)

val wrap :
  turn:Double_turn.t ->
  partner_moves:int list ->
  unit Pokemon_battle.Battle.game_steps ->
  unit Pokemon_battle.Battle.game_steps
(** At the partner's menu, its slots in order past those the game refused it
    before; every one refused is the script's one refusal. *)
