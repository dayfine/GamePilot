(** What a lost battle shows on one frame, for {!Battle_steps}: the court gone
    black and the line about rushing the fainted party to a Pokécenter printing
    in a person's light grey dialog box on it, before the overworld at the last
    Pokécenter. The fork's trainer battle (PokemonSV_WorldNavigation.cpp) reads
    no loss: it presses A until the overworld. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The dialog box's probes ({!Sv_readers.Dialog_box.probes}): the black boxes
    are the battle's own menus' and party rows'. Without them no loss is read,
    so every battle subscribes them, or {!Battle_intro.probes}, which hold them.
*)

val shown : Effects.measurements -> bool
(** Every battle-menu and party-row box the battle reads black, and the grey
    dialog box ({!Sv_readers.Dialog_box.grey_box}) up. *)

val reason : string
(** The failure a battle that reads {!shown} gives. *)
