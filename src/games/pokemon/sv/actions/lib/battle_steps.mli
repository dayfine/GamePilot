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
(** Probes {!make} reads: overworld, battle/move/party menus and the dialog box
    (a loss, {!Battle_blackout}), plus HP when [with_hp], party health when
    [double], the intro's arrow when [confirm_intro] or [end_on_dialog], and
    Yes/No when [wild]. *)

val make :
  ?terastallize:bool ->
  ?terastallize_every_turn:bool ->
  ?confirm_intro:bool ->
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
    and wild-battle "Use next Pokemon?" prompts. *)
