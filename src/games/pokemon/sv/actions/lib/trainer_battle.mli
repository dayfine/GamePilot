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
  ?bag_icons:Sv_readers.Battle_bag_icons.t ->
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  ?may_not_start:bool ->
  ?end_on_dialog:bool ->
  ?double:bool ->
  ?moves:int list ->
  ?partner_moves:int list ->
  ?wild_template:Effects.template_hash ->
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, string) result
(** Plays the battle with {!script} over [moves] (a double's partner:
    {!Partner_moves}): heals by [heal] as {!Heal_policy.Heal_guard} allows (a
    double's left battler only), Terastallizes, confirms the intro, ends at the
    talk; a wild battle ([wild_template]) is fought, then fails. With
    [may_not_start] the overworld before any battle ends it
    ({!Battle_steps.make}). *)
