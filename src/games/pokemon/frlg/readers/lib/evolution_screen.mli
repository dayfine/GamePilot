(** Reader: what may be an evolution, so nothing presses B on it (any B cancels
    one: pokefirered evolution_scene.c). Ported from the fork's
    EvolutionHold::holds (Programs/AutoStory/
    PokemonFRLG_AutoStoryBattleDecisions). A trainer's lines and a wild or
    double battle's opening look the same: the caller decides (the fork: only
    after a turn that attacked). No probes of its own: subscribe
    {!Battle_screen}, {!Battle_text_arrow}, {!Battle_yes_no} and
    {!Dark_corners}'s. Not yet checked on a capture of an evolution. *)

val evolution_shows : Effects.measurements -> bool
