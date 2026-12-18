(** A plan's [trainer_battle] event on the console: the wild ball button's
    template and, for a heal rule of an item kind, the Bag's icons read from the
    repo when the battle starts, then {!Sv_actions.Trainer_battle.run}. *)

val run :
  backend:Wire.backend ->
  log:(string -> unit) ->
  heal:Heal_policy.Heal_rule.t list ->
  partner_heal:Heal_policy.Heal_rule.t list ->
  terastallize:bool ->
  terastallize_every_turn:bool ->
  confirm_intro:bool ->
  end_on_dialog:bool ->
  event_timeout_s:int ->
  double:bool ->
  moves:int list ->
  partner_moves:int list option ->
  (unit, Engine_run.Failure.cause) result
(** The battle fought; a template or icons not read, or the battle failed, is
    the [trainer_battle] failure. *)
