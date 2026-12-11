(** A double's partner heals ({!Double_turn}): at the partner's menu, the lower
    of our two cards' HP bars under a rule's [hp_below] gets the rule's item,
    aimed by the party column's cursor and never guessed. GamePilot's own: the
    fork's doubles mash A. Only [Hp_below] rules: a heal is worth an item only
    with 30+ HP missing, but a bar gives a share, not HP; under 60%, any battler
    with 75+ max HP already misses more than 30, so that check is skipped. *)

val wrap :
  log:(string -> unit) ->
  turn:Double_turn.t ->
  rules:Heal_policy.Heal_rule.t list ->
  use_kind:(on_slot:int option -> Heal_policy.Heal_rule.item_kind -> bool) ->
  unit Pokemon_battle.Battle.game_steps ->
  unit Pokemon_battle.Battle.game_steps
(** The partner's menu heals by [rules] as above, with [use_kind] for a rule of
    an item kind (its target checked); the left battler's menu, and every menu
    with no [rules], pass through unchanged. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Both cards' HP bars and the Bag's party column cursor. *)
