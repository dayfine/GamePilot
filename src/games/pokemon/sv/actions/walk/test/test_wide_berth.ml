(* Sv_walk.Wide_berth: where a sighting stands on the ground, and the turn a
   walk takes around the Pokémon ahead and back to its line. *)
open OUnit2
open Matchers
module Wide_berth = Sv_walk.Wide_berth

let sighting ~feet_x ~feet_y : Sv_readers.Meadow_pokemon.sighting =
  { x = feet_x -. 20.; y = feet_y -. 60.; w = 40.; h = 60.; grass = 0.8 }

let position ~feet_x ~feet_y =
  Wide_berth.ground_position (sighting ~feet_x ~feet_y)

let position_text = function
  | Some (p : Wide_berth.pokemon) -> Printf.sprintf "%.1f %.1f" p.ahead p.side
  | None -> "none"

let ground_cases =
  [
    ("at the player's feet", (960., 870.), "0.0 0.0");
    ("a third up the ground", (960., 600.), "1.3 0.0");
    ("ahead", (960., 500.), "2.3 0.0");
    ("far ahead", (960., 400.), "4.0 0.0");
    ("ahead and right", (1406., 544.), "1.8 1.2");
    ("beside on the left", (51., 638.), "1.0 -2.0");
    ("above the horizon", (960., 160.), "none");
  ]

let ground_case (name, (feet_x, feet_y), want) =
  name >:: fun _ ->
  assert_that
    (position_text (position ~feet_x ~feet_y))
    (equal_to ~printer:Fun.id want)

let at ahead side : Wide_berth.pokemon = { ahead; side }
let tick = 100
let turn pokemon = Wide_berth.turn Wide_berth.on_line pokemon

let turn_cases =
  [
    ("nothing in view", [], 0.);
    ("far to the side", [ at 3. 4. ], 0.);
    ("beyond reach", [ at 9. 0. ], 0.);
    ("behind", [ at (-1.) 0.2 ], 0.);
    ("dead ahead, left by default", [ at 3. 0. ], -50.);
    ("ahead a little right, turn left", [ at 3. 0.5 ], -40.);
    ("ahead a little left, turn right", [ at 3. (-0.5) ], 40.);
    ( "a wall of them, the widest turn",
      [ at 1.5 (-1.); at 1.5 0.; at 1.5 1. ],
      -60. );
    ("the gap between two is too narrow", [ at 3. (-1.); at 3. 1. ], 60.);
    ("at the player's side: the party, not turned from", [ at 0.8 0.5 ], 0.);
    ("a wide gap is taken straight", [ at 3. (-2.); at 3. 2. ], 0.);
  ]

let clear_of_cases =
  [
    ("beside and a little ahead: the widest turn away", at 0.6 (-0.6), 60.);
    ("ahead and wide of the path already", at 3. 2.5, 0.);
    ("behind", at (-0.5) 0.3, 0.);
  ]

let clear_of_case (name, pokemon, want) =
  name >:: fun _ ->
  assert_that
    (Wide_berth.clear_of pokemon)
    (equal_to ~printer:string_of_float want)

let turn_case (name, pokemon, want) =
  name >:: fun _ ->
  assert_that (turn pokemon) (equal_to ~printer:string_of_float want)

(* Run [ticks] ticks past a Pokémon that stays where the world put it. *)
let rec run t ~ticks ~pokemon ~ahead_gone turns =
  if ticks = 0 then (t, List.rev turns)
  else
    let seen =
      List.filter_map
        (fun (p : Wide_berth.pokemon) ->
          let ahead = p.ahead -. ahead_gone in
          if ahead > 0. then
            Some { Wide_berth.ahead; side = p.side -. Wide_berth.off_line t }
          else None)
        pokemon
    in
    let deg = Wide_berth.turn t seen in
    let t = Wide_berth.moved t ~dt_ms:(float_of_int tick) ~deg in
    run t ~ticks:(ticks - 1) ~pokemon
      ~ahead_gone:(ahead_gone +. (cos (deg *. Float.pi /. 180.) *. 0.1))
      (deg :: turns)

let passes_and_returns _ =
  let t, turns =
    run Wide_berth.on_line ~ticks:120 ~pokemon:[ at 3. 0.3 ] ~ahead_gone:0. []
  in
  assert_bool "it turns left first" (List.hd turns < 0.);
  assert_bool "it turns right to come back"
    (List.exists (fun d -> d > 0.) turns);
  assert_bool "it ends on its line" (Float.abs (Wide_berth.off_line t) <= 0.06);
  assert_that (List.nth turns 119) (equal_to ~printer:string_of_float 0.)

(* A sighting that shows in one frame of three: the turn away is held between
   them instead of flipping to the way back, and is let go a second after. *)
let holds_through_flicker _ =
  let frame (t, turns) i =
    let seen = if i mod 3 = 0 && i < 12 then [ at 3. 0.3 ] else [] in
    let t = Wide_berth.seen t seen in
    let deg = Wide_berth.turn t seen in
    (Wide_berth.moved t ~dt_ms:(float_of_int tick) ~deg, deg :: turns)
  in
  let _, turns =
    List.fold_left frame (Wide_berth.on_line, []) (List.init 30 Fun.id)
  in
  let turns = List.rev turns in
  let held = List.filteri (fun i _ -> i < 19) turns in
  assert_bool "one turn away, held"
    (List.for_all (fun d -> d = List.hd turns) held);
  assert_bool "away is to the left" (List.hd turns < 0.);
  assert_bool "then it comes back" (List.nth turns 22 > 0.)

(* Two Pokémon, one to each side, seen in turn: the turn keeps the side it
   took first instead of flipping from one to the other. *)
let keeps_its_side _ =
  let frame (t, turns) i =
    let seen = if i mod 2 = 0 then [ at 3. 0.3 ] else [ at 3. (-0.3) ] in
    let t = Wide_berth.seen t seen in
    let deg = Wide_berth.turn t seen in
    (Wide_berth.moved t ~dt_ms:(float_of_int tick) ~deg, deg :: turns)
  in
  let _, turns =
    List.fold_left frame (Wide_berth.on_line, []) (List.init 8 Fun.id)
  in
  assert_bool "every turn is to the left" (List.for_all (fun d -> d < 0.) turns)

(* Sightings close on both sides, no turn clear: the turn stays on the side
   it took first. *)
let stays_when_boxed_in _ =
  let seen = [ at 1.5 0.4; at 1.5 (-0.5) ] in
  let frame (t, turns) _ =
    let t = Wide_berth.seen t seen in
    let deg = Wide_berth.turn t seen in
    (Wide_berth.moved t ~dt_ms:(float_of_int tick) ~deg, deg :: turns)
  in
  let _, turns =
    List.fold_left frame (Wide_berth.on_line, []) (List.init 8 Fun.id)
  in
  let first = List.nth turns (List.length turns - 1) in
  assert_bool "one side throughout"
    (List.for_all (fun d -> d *. first > 0.) turns)

(* A walk already 3 s left of its line turns right of a Pokémon that the
   nearest-side rule would pass on the left. *)
let detour_is_bounded _ =
  let far_left = Wide_berth.moved Wide_berth.on_line ~dt_ms:4000. ~deg:(-60.) in
  let seen = [ at 3. 0.3 ] in
  assert_bool "on the line it turns left" (turn seen < 0.);
  assert_bool "3 s off to the left it turns right"
    (Wide_berth.turn (Wide_berth.seen far_left seen) seen > 0.)

let along_cases =
  [
    ("stick up: as the camera sees it", (0., 1.), "3.0 1.0");
    ("stick right: what was right is ahead", (1., 0.), "1.0 -3.0");
    ("stick down: behind", (0., -1.), "-3.0 -1.0");
  ]

let along_case (name, stick, want) =
  name >:: fun _ ->
  assert_that
    (position_text (Some (Wide_berth.along ~stick (at 3. 1.))))
    (equal_to ~printer:Fun.id want)

let turned_cases =
  [
    ("no turn", 0., (0., 1.), (0., 1.));
    ("a quarter right", 90., (0., 1.), (1., 0.));
    ("a quarter left", -90., (0., 1.), (-1., 0.));
  ]

let turned_case (name, deg, stick, (wx, wy)) =
  name >:: fun _ ->
  let x, y = Wide_berth.turned deg stick in
  assert_bool
    (Printf.sprintf "got %.3f %.3f" x y)
    (Float.abs (x -. wx) < 1e-9 && Float.abs (y -. wy) < 1e-9)

let () =
  run_test_tt_main
    ("wide_berth"
    >::: [
           "ground position" >::: List.map ground_case ground_cases;
           "turn" >::: List.map turn_case turn_cases;
           "clear of one" >::: List.map clear_of_case clear_of_cases;
           "a Pokémon is passed and the line regained" >:: passes_and_returns;
           "a flickering sighting holds one turn" >:: holds_through_flicker;
           "two Pokémon in turn keep one side" >:: keeps_its_side;
           "boxed in on both sides keeps one side" >:: stays_when_boxed_in;
           "a detour stops 3 s off the line" >:: detour_is_bounded;
           "along the stick" >::: List.map along_case along_cases;
           "turned stick" >::: List.map turned_case turned_cases;
         ])
