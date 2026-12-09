(** SV trainer battle runner over {!Pokemon_battle.Scripted_battle}: selects
    moves in priority order (rotating past Disabled / 0-PP moves on refusal) and
    sends in healthy party members if the lead faints, until the overworld
    returns. A loss ({!Battle_blackout}) fails the battle. *)

val script : moves:int list -> unit Pokemon_battle.Battle_script.t
(** Attacks with the move slots [moves] in order (the next on a refusal) and
    sends in party slots 1..5 if the lead faints. Level-ups are answered by
    {!Battle_level_up_steps.policy}: evolutions run, no move is learned. *)

val run :
  ?heal:Heal_policy.Heal_rule.t list ->
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  ?end_on_dialog:bool ->
  ?double:bool ->
  ?moves:int list ->
  ?wild_template:Effects.template_hash ->
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, string) result
(** Plays the trainer battle to completion with {!script} over [moves], with the
    options asked (each one's how is at its definition); with [wild_template], a
    wild battle (its ball button at a menu) is fought, then fails. *)
