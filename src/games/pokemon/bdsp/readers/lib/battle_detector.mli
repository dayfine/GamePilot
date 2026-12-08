(** Reader: BDSP wild-battle main menu (Fight / Pokémon / Bag / Run).

    Ported from
    [SerialPrograms/Source/PokemonBDSP/Inference/Battles/PokemonBDSP_BattleMenuDetector.cpp]:
    checks the red Fight button on the battle menu. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probe {!shown} needs, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** [true] when the red Fight button of the battle menu is visible. *)
