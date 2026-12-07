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
(** The probes {!make} reads ({!Sv_readers.Overworld}, {!Battle_intro.probes} (a
    dialog box and the intro arrow) when [confirm_intro],
    {!Sv_readers.Battle_menu}, {!Sv_readers.Battle_move_menu},
    {!Sv_readers.Battle_party_menu}, plus {!Sv_readers.Battle_hp} when [with_hp]
    is [true], default [false], and {!Sv_readers.Battle_party_health} when
    [double]: a send-in then goes straight to the first bench member with HP
    left. Without it, a send-in tries each slot and the game refuses a fainted
    one. [end_on_dialog] adds {!Battle_intro.probes}, [wild]
    {!Sv_readers.Yes_no}'s. *)

val make :
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  ?double:bool ->
  ?end_on_dialog:bool ->
  ?wild:bool ->
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  unit Pokemon_battle.Battle.game_steps
(** Live {!Pokemon_battle.Battle.game_steps} for SV battles. The caller
    subscribes {!probes} first. When [terastallize] (default [false]) is [true],
    presses [R] before [A] on the first move confirmation to Terastallize the
    active Pokémon. [confirm_intro] (pass it to {!probes} too) presses [A] only
    on an intro line ({!Battle_intro.line}: a dialog box or the boxless intro
    arrow) while no battle screen shows ({!Battle_intro.battle_screen}), until a
    battle menu is seen (never blind: an A on the first action menu would pick
    Fight unread). When [double] (default [false]) is [true], each move is also
    confirmed on the double battle's target screen (the game's default target, a
    foe). With [end_on_dialog] (default [false]; pass it to {!probes} too), the
    battle is over, once a battle menu was seen, at a dialog box with its arrow
    and no battle screen (as the fork's battle that stops at a dialog box, a
    Titan battle's talk), and nothing is pressed while such a box prints. With
    [wild] (default [false]; to {!probes} too), a Yes/No with no battle screen
    after a menu is "Use next Pokemon?" ({!Pokemon_battle.Battle.Use_next}); a
    Yes answer moves the cursor to Yes and presses A, a No presses B (as every
    answer did before). *)
