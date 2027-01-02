open Dodge_walk

let stick_refused failed why = failed "stick_refused" why
let way_lost failed why = failed "way_lost" why

let no_scene failed =
  way_lost failed "the way is at its end, and no scene came."

let battles_allowed walk = if Option.is_some walk.way then 8 else 3

let too_many_battles failed walk =
  failed "leg_interrupted"
    (Printf.sprintf
       "more than %d wild battles cut the walk: the Pokémon there are not \
        being passed."
       (battles_allowed walk))

let ms_per_s = 1000

(* A story scene can run for 22 s before its first text box. *)
let unknown_screen_ms = 40_000

let unknown_screen failed =
  failed "unknown_screen"
    (Printf.sprintf
       "the overworld went as the sticks ended, and no battle, dialog or \
        overworld came in %d s."
       (unknown_screen_ms / ms_per_s))

let fell failed =
  failed "fell"
    "fell off the path: separation dialog on a black screen off the overworld."

let no_way failed =
  failed "no_way" "the walk stood for a minute and got no way."
