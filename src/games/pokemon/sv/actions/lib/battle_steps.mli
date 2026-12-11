(** SV adapter for {!Pokemon_battle.Battle.game_steps}: drives normal SV trainer
    battles through {!Effects} and {!Sv_readers} (battle menu, move menu,
    forced-switch party menu, and overworld). *)

val probes :
  ?with_hp:bool ->
  ?confirm_intro:bool ->
  ?double:bool ->
  ?end_on_dialog:bool ->
  ?wild:bool ->
  picture:Wire.box ->
  unit ->
  Wire.probe_spec list
(** Probes {!make} reads: overworld, battle/move/party menus, plus HP when
    [with_hp], party health when [double], intro/dialog when [confirm_intro] or
    [end_on_dialog], and Yes/No when [wild]. *)

val make :
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  ?may_not_start:bool ->
  ?double:bool ->
  ?turn:Double_turn.t ->
  ?end_on_dialog:bool ->
  ?wild:bool ->
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  unit Pokemon_battle.Battle.game_steps
(** Live {!Pokemon_battle.Battle.game_steps} for SV battles (subscribe {!probes}
    with matching flags first): Terastallizing, intro confirmation, a double's
    targets (each move moving [turn] to the next battler), dialog-ended battles
    and wild-battle "Use next Pokemon?" prompts. With [may_not_start], A through
    the talk before the battle, and an overworld that stays 3 s before any
    battle ends it with no battle fought (a battle the game starts on some saves
    only). *)
