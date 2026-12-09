(** Reader: the X under the ball button of a wild battle's action menu (1080p),
    which a trainer's or a Titan's battle lacks: {!template}, the X's white
    glyph on its navy disc, searched in x 920 to 1000, y 910 to 990, ink 200 up
    on every channel. A wild battle with no ball in the Bag shows no button
    either.

    GamePilot's own: the fork's trainer battles (run_trainer_battle_press_A in
    PokemonSV_WorldNavigation.cpp) fight whichever battle shows. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/wild_ball_x.png"] from the repo
    root. *)

val probes :
  picture:Wire.box -> template:Effects.template_hash -> Wire.probe_spec list
(** The X's search. *)

val shown : Effects.measurements -> bool
(** The X: the search scoring 0.03 or less; [false] when the probe is missing.
*)
