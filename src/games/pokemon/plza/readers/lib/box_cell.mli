(** Reader: the Boxes' cursor is on a cell that holds a Pokémon: the summary
    panel shows on the right, both ends of its white name bar white
    ({!Switch.Box_color.is_white}); an empty cell shows no panel. Ported from
    PokemonLZA_BoxDetection.cpp.

    Where it differs: the fork also matches the right stick's icon beside the
    panel (PokemonLZA_ButtonDetector.cpp); here the white ends alone, read only
    on the Boxes ({!Boxes_screen}), where the panel is the only white. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two ends' [core.color_stats@1] probes. *)

val holds_pokemon : Effects.measurements -> bool
(** Both ends are white; [false] when a probe is missing. *)
