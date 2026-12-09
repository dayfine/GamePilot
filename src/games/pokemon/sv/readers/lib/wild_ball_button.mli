(** Reader: the X under the ball button at the bottom middle of a wild battle's
    action menu (1080p), the shortcut that throws a ball. A trainer's battle and
    a Titan's show no ball button. The X's white glyph on its small navy disc (x
    944 to 975, y 934 to 965, cut from 05.20 testing-4's wild Glimmet) is
    {!template}, searched in x 920 to 1000, y 910 to 990 with ink every channel
    200 up. Wild action menus score 0.006 at most, brightness, a channel and a
    grey shift included; SV trainer and Titan menus 0.12 at least, other games'
    frames 0.065 at least.

    GamePilot's own: the fork's trainer battles (run_trainer_battle_press_A in
    PokemonSV_WorldNavigation.cpp) fight whichever battle shows. A wild battle
    with no ball in the Bag shows no button, so a menu without it is no proof of
    a trainer's battle. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/wild_ball_x.png"] from the repo
    root. *)

val probes :
  picture:Wire.box -> template:Effects.template_hash -> Wire.probe_spec list
(** The X's search. *)

val shown : Effects.measurements -> bool
(** The X: the search scoring 0.03 or less; [false] when the probe is missing.
*)
