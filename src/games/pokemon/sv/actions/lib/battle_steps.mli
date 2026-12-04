(** SV adapter for {!Pokemon_battle.Battle.game_steps}: drives normal SV trainer
    battles through {!Effects} and {!Sv_readers} (battle menu, move menu,
    forced-switch party menu, and overworld). *)

val probes : ?with_hp:bool -> picture:Wire.box -> unit -> Wire.probe_spec list
(** The probes {!make} reads ({!Sv_readers.Overworld},
    {!Sv_readers.Battle_menu}, {!Sv_readers.Battle_move_menu},
    {!Sv_readers.Battle_party_menu}, plus {!Sv_readers.Battle_hp} when [with_hp]
    is [true], default [false]). *)

val make :
  ?terastallize:bool ->
  ?confirm_intro:bool ->
  log:(string -> unit) ->
  unit ->
  unit Pokemon_battle.Battle.game_steps
(** Live {!Pokemon_battle.Battle.game_steps} for SV battles. The caller
    subscribes {!probes} first. When [terastallize] (default [false]) is [true],
    presses [R] before [A] on the first move confirmation to Terastallize the
    active Pokémon. [confirm_intro] uses [A] until a battle menu is seen. *)
