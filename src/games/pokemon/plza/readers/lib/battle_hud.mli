(** Reader: the battle HUD is up, the fork's battle-started event
    (PokemonLZA_AutoStoryScreenEvents.cpp): the A of ["X A: Select Move"] at the
    bottom centre (an {!Interact_prompt} match), or the lead's panel (level
    badge and HP bar) with the stat markers or the trainer's Poké Balls
    (PokemonLZA_BattleHudDetectors.cpp, every box and bound as the fork measures
    it on 1080p).

    Where it differs: the fork tests the HP bar's fill and trough at once; here
    the bar is seven probes whose shares are summed. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** Every probe {!shown} needs. *)

val hint_shown : Effects.measurements -> bool
(** The battle hint's A. *)

val panel_shown : Effects.measurements -> bool
(** The lead's panel: the level badge and the HP bar. *)

val markers_shown : Effects.measurements -> bool
(** The stat markers: one slot with the triangle and three or more empty. *)

val trainer_balls_shown : Effects.measurements -> bool
(** The trainer's Poké Balls: one slot with a ball. *)

val lead_hp : Effects.measurements -> float option
(** The lead's HP, about 0 to 1: the share of the HP bar in the fill colours,
    while the level badge shows; [None] without the badge. Any HP over about 70%
    reads 0.89. Ours: the fork reads no HP in a story battle. *)

val shown : Effects.measurements -> bool
(** The hint, or the panel with the markers or the trainer's balls. *)
