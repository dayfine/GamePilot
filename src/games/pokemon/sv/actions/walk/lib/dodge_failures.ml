open Dodge_walk

let battles_allowed (setup : setup) =
  if Option.is_some setup.next_way then 8 else 3

let too_many_battles failed setup =
  failed "leg_interrupted"
    (Printf.sprintf
       "%d wild battles cut the wide-gap sticks; the Pokémon there are not \
        being passed."
       (battles_allowed setup))

let stalled failed held_ms =
  failed "leg_stalled"
    (Printf.sprintf "walk stalled (%d ms) after 1 escape sidestep." held_ms)

let fell failed =
  failed "leg_fell"
    "cliff fall detected (player absent from torso anchor for ~2 s)."

let unknown_screen_ms = 12_000

let unknown_screen failed =
  failed "unknown_screen"
    "the overworld went as the sticks ended, and no battle, dialog or \
     overworld came in 12 s."

let no_way failed =
  failed "no_way" "the walk stood for a minute and got no way."

let keyframe_not_reached failed gate =
  failed "keyframe_not_reached"
    ("the timed sticks ran out before the key frames matched ("
    ^ Sv_rules.Keyframe_gate.to_string gate
    ^ ").")
