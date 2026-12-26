(* Sv_walk.Pokemon_dodge: where a sighting stands on the ground, and the turn a
   walk takes around the Pokémon ahead and back to its line. *)
open OUnit2
open Matchers
module Pokemon_dodge = Sv_walk.Pokemon_dodge

(* A sighting whose feet are at a pixel, [h] pixels tall. *)
let sighting ~feet_x ~feet_y ~h : Sv_readers.Overworld_pokemon.sighting =
  { x = feet_x -. 20.; y = feet_y -. h; w = 40.; h; grass = 0.8 }

let position ~feet_x ~feet_y ~h =
  Pokemon_dodge.ground_position (sighting ~feet_x ~feet_y ~h)

let position_text = function
  | Some (p : Pokemon_dodge.pokemon) ->
      Printf.sprintf "%.1f %.1f" p.ahead p.side
  | None -> "none"

(* Each with the height a Pokémon 1.25 m tall shows where it stands, so the
   feet's row alone places it. *)
let level_ground_cases =
  [
    ("at the player's feet", (960., 870., 165.), "0.0 0.0");
    ("a third up the ground", (960., 600., 104.), "1.2 0.0");
    ("ahead", (960., 500., 82.), "2.2 0.0");
    ("far ahead", (960., 400., 59.), "4.1 0.0");
    ("ahead and right", (1406., 544., 92.), "1.7 1.2");
    ("beside on the left", (51., 638., 113.), "1.0 -2.0");
  ]

(* The feet's row misplaces a Pokémon off level ground; its height on screen
   bounds the depth. *)
let sloping_ground_cases =
  [
    ( "small at the player's feet: on lower ground, as near as a small one",
      (960., 870., 60.),
      "1.2 0.0" );
    ( "small beside the player's hand, left: lower ground",
      (660., 845., 65.),
      "1.0 -0.7" );
    ( "large far up the ground: on a rise, as far as a tall one",
      (960., 400., 200.),
      "0.4 0.0" );
    ( "above the horizon: as near as a small one of its height",
      (960., 160., 60.),
      "1.4 0.0" );
  ]

let ground_case (name, (feet_x, feet_y, h), want) =
  name >:: fun _ ->
  assert_that
    (position_text (position ~feet_x ~feet_y ~h))
    (equal_to ~printer:Fun.id want)

let at ahead side : Pokemon_dodge.pokemon = { ahead; side }
let tick = 100

(* The walk after the Pokémon were seen in enough frames to be believed. *)
let seen_enough t pokemon =
  List.fold_left
    (fun t _ -> Pokemon_dodge.seen t pokemon)
    t
    (List.init Sv_walk.Pokemon_tracks.confirm_hits Fun.id)

let turn pokemon =
  Pokemon_dodge.turn (seen_enough Pokemon_dodge.on_line pokemon) pokemon

let no_turn_cases =
  [
    ("nothing in view", []);
    ("far to the side", [ at 3. 4. ]);
    ("beyond reach", [ at 9. 0. ]);
    ("behind", [ at (-1.) 0.2 ]);
    ("a wide gap is taken straight", [ at 3. (-2.5); at 3. 2.5 ]);
  ]

let no_turn_case (name, pokemon) =
  name >:: fun _ ->
  assert_that (turn pokemon) (equal_to ~printer:string_of_float 0.)

let seen_once_is_not_believed _ =
  let pokemon = [ at 3. 0. ] in
  assert_that
    (Pokemon_dodge.turn
       (Pokemon_dodge.seen Pokemon_dodge.on_line pokemon)
       pokemon)
    (equal_to ~printer:string_of_float 0.)

(* (name, Pokémon, the side turned to: -1 left, 1 right) *)
let side_cases =
  [
    ("ahead a little right, turn left", [ at 3. 0.5 ], -1.);
    ("ahead a little left, turn right", [ at 3. (-0.5) ], 1.);
    ("two on the right, turn left", [ at 2. 0.4; at 3. 1. ], -1.);
  ]

let side_case (name, pokemon, side) =
  name >:: fun _ ->
  let deg = turn pokemon in
  assert_bool (Printf.sprintf "turned %.0f" deg) (deg *. side > 0.)

let turns_from_dead_ahead _ =
  let deg = turn [ at 3. 0. ] in
  assert_bool (Printf.sprintf "turned %.0f" deg) (Float.abs deg >= 15.)

module Float_ord = struct
  type t = float

  let compare = Float.compare
  let show = Printf.sprintf "%.1f"
end

let wall_takes_a_wide_turn _ =
  let deg = Float.abs (turn [ at 1.5 (-1.); at 1.5 0.; at 1.5 1. ]) in
  assert_that deg (ge (module Float_ord) 15.);
  assert_that deg (le (module Float_ord) 45.)

let clear_of_cases =
  [
    ("ahead and wide of the path already", at 3. 2.5, 0.);
    ("behind", at (-0.5) 0.3, 0.);
  ]

let clear_of_case (name, pokemon, want) =
  name >:: fun _ ->
  assert_that
    (Pokemon_dodge.clear_of pokemon)
    (equal_to ~printer:string_of_float want)

let clear_of_one_beside _ =
  let deg = Pokemon_dodge.clear_of (at 0.6 (-0.6)) in
  assert_bool (Printf.sprintf "turned %.0f" deg) (deg >= 40. && deg <= 45.)

let clear_of_picks_smallest_clear_angle _ =
  let deg = Pokemon_dodge.clear_of (at 2.0 (-0.4)) in
  assert_bool (Printf.sprintf "turned %.0f" deg) (deg > 0. && deg <= 30.)

let radians deg = deg *. Float.pi /. 180.

(* A Pokémon in the world: where it stands along and across the walk's line
   at the start, and how fast it walks across it (to the right), in seconds of
   running a second. *)
type wild = { along : float; across : float; crossing : float }

let stands along across = { along; across; crossing = 0. }

let turns_text turns =
  String.concat " " (List.map (Printf.sprintf "%.0f") turns)

(* Run [ticks] ticks of 100 ms past the [wilds], each seen on a tick [shows]
   allows while it is ahead: the walk's state, its turns, and how near it came
   to any of them. *)
let drive ?(shows = fun ~tick:_ ~index:_ -> true) ~ticks wilds =
  let frame (t, gone, nearest, turns) tick_no =
    let s = float_of_int tick_no *. 0.1 in
    let off = Pokemon_dodge.off_line t in
    let placed =
      List.map
        (fun w -> (w.along -. gone, w.across +. (w.crossing *. s) -. off))
        wilds
    in
    let seen =
      List.filteri (fun index _ -> shows ~tick:tick_no ~index) placed
      |> List.filter_map (fun (ahead, side) ->
             if ahead > 0. then Some (at ahead side) else None)
    in
    let t = Pokemon_dodge.seen t seen in
    let deg = Pokemon_dodge.turn t seen in
    ( Pokemon_dodge.moved t ~dt_ms:(float_of_int tick) ~deg,
      gone +. (cos (radians deg) *. 0.1),
      List.fold_left
        (fun n (ahead, side) -> Float.min n (Float.hypot ahead side))
        nearest placed,
      deg :: turns )
  in
  let t, _, nearest, turns =
    List.fold_left frame
      (Pokemon_dodge.on_line, 0., Float.infinity, [])
      (List.init ticks Fun.id)
  in
  (t, List.rev turns, nearest)

let assert_clear
    ?(gap = Pokemon_dodge.safety.contact +. Pokemon_dodge.safety.margin) nearest
    =
  assert_bool
    (Printf.sprintf "it keeps its gap: %.2f" nearest)
    (nearest >= gap -. 0.2)

let passes_and_returns _ =
  let t, turns, nearest = drive ~ticks:120 [ stands 3. 0.3 ] in
  let first = List.find (fun d -> d <> 0.) turns in
  assert_bool "it turns left first" (first < 0.);
  assert_bool "it turns right to come back"
    (List.exists (fun d -> d > 0.) turns);
  assert_clear nearest;
  assert_bool
    (Printf.sprintf "it ends on its line: %.2f" (Pokemon_dodge.off_line t))
    (Float.abs (Pokemon_dodge.off_line t) <= 0.1)

(* One walking across the line from the right: the walk passes behind it, on
   the side it came from, instead of running along beside it. *)
let lets_a_crosser_pass _ =
  let _, turns, nearest =
    drive ~ticks:60 [ { along = 3.; across = 1.5; crossing = -0.6 } ]
  in
  assert_clear nearest;
  (* Its speed is known from the fifth frame; it has crossed by the twentieth. *)
  let passing = List.filteri (fun i _ -> i >= 5 && i < 20) turns in
  assert_bool
    ("it turns right, behind it, while it crosses: " ^ turns_text turns)
    (List.for_all (fun d -> d > 0.) passing)

(* A sighting that shows in one frame of three: once believed (its third
   showing), the turn away is held between them instead of flipping back. *)
let holds_through_flicker _ =
  let shows ~tick ~index:_ = tick mod 3 = 0 in
  let _, turns, nearest = drive ~shows ~ticks:40 [ stands 3. 0.3 ] in
  let held = List.filteri (fun i _ -> i >= 6 && i < 15) turns in
  assert_bool
    ("away is to the left, held: " ^ turns_text turns)
    (List.for_all (fun d -> d < 0.) held);
  assert_clear nearest

(* Two Pokémon, one to each side of the line, seen in turn: the walk goes
   round both on one side instead of flipping from one to the other. *)
let keeps_its_side _ =
  let shows ~tick ~index = tick mod 2 = index in
  let _, turns, nearest =
    drive ~shows ~ticks:60 [ stands 3. 0.6; stands 3. (-0.6) ]
  in
  let passing = List.filteri (fun i _ -> i < 25) turns in
  let turned = List.filter (fun d -> d <> 0.) passing in
  assert_bool "it turns" (turned <> []);
  assert_bool
    ("one side until they are passed: " ^ turns_text turns)
    (List.for_all (fun d -> d *. List.hd turned > 0.) turned);
  assert_clear nearest

(* A walk already 3 s left of its line turns right of a Pokémon that it would
   pass on the left from its line. *)
let detour_is_bounded _ =
  let far_left =
    Pokemon_dodge.moved Pokemon_dodge.on_line ~dt_ms:4000. ~deg:(-60.)
  in
  let seen = [ at 3. 0.3 ] in
  let off = seen_enough far_left seen in
  assert_bool "on the line it turns left" (turn seen < 0.);
  assert_bool "3 s off to the left it turns right"
    (Pokemon_dodge.turn off seen > 0.)

(* At the leg's end the way back is to the end point, not along the line. *)
let heads_for_the_end_point _ =
  let t = Pokemon_dodge.start ~length:4. in
  let t = Pokemon_dodge.moved t ~dt_ms:3000. ~deg:(-30.) in
  let near_end = Pokemon_dodge.turn t [] in
  let long =
    Pokemon_dodge.moved Pokemon_dodge.on_line ~dt_ms:3000. ~deg:(-30.)
  in
  assert_bool
    (Printf.sprintf "%.0f is a wider turn than %.0f" near_end
       (Pokemon_dodge.turn long []))
    (near_end > Pokemon_dodge.turn long []);
  assert_bool "the end is nearer by the end point than along the line"
    (Pokemon_dodge.to_end_ms t > 1000.)

let along_cases =
  [
    ("stick up: as the camera sees it", (0., 1.), "3.0 1.0");
    ("stick right: what was right is ahead", (1., 0.), "1.0 -3.0");
    ("stick down: behind", (0., -1.), "-3.0 -1.0");
  ]

let along_case (name, stick, want) =
  name >:: fun _ ->
  assert_that
    (position_text (Some (Pokemon_dodge.along ~stick (at 3. 1.))))
    (equal_to ~printer:Fun.id want)

(* Turned aside for 2 s of a line 20 s long, with 15 s of it left to run. *)
let goes_on_from_here _ =
  let line =
    Pokemon_dodge.on_path (Sv_nav.Recorded_path.straight ~length:20.)
  in
  let aside =
    Pokemon_dodge.moved line ~camera_turn:0. ~stick:(0., 1.) ~dt_ms:2_000.
      ~deg:90.
  in
  let from_here = Pokemon_dodge.line_from_here aside ~left:15. in
  assert_that (Pokemon_dodge.off_line aside) (float_equal 2.);
  assert_that (Pokemon_dodge.off_line from_here) (float_equal 0.);
  assert_that (Pokemon_dodge.to_end_ms from_here) (float_equal 15_000.)

let turned_cases =
  [
    ("no turn", 0., (0., 1.), (0., 1.));
    ("a quarter right", 90., (0., 1.), (1., 0.));
    ("a quarter left", -90., (0., 1.), (-1., 0.));
  ]

let turned_case (name, deg, stick, (wx, wy)) =
  name >:: fun _ ->
  let x, y = Pokemon_dodge.turned deg stick in
  assert_bool
    (Printf.sprintf "got %.3f %.3f" x y)
    (Float.abs (x -. wx) < 1e-9 && Float.abs (y -. wy) < 1e-9)

let () =
  run_test_tt_main
    ("dodge_pokemon"
    >::: [
           "level ground" >::: List.map ground_case level_ground_cases;
           "sloping ground" >::: List.map ground_case sloping_ground_cases;
           "no turn" >::: List.map no_turn_case no_turn_cases;
           "seen once is not believed" >:: seen_once_is_not_believed;
           "the side turned to" >::: List.map side_case side_cases;
           "dead ahead is turned from" >:: turns_from_dead_ahead;
           "a wall of them takes a wide turn" >:: wall_takes_a_wide_turn;
           "clear of one" >::: List.map clear_of_case clear_of_cases;
           "clear of one beside" >:: clear_of_one_beside;
           "clear of picks smallest clear angle"
           >:: clear_of_picks_smallest_clear_angle;
           "a Pokémon is passed and the line regained" >:: passes_and_returns;
           "one crossing the line is let pass" >:: lets_a_crosser_pass;
           "a flickering sighting holds one turn" >:: holds_through_flicker;
           "two Pokémon in turn keep one side" >:: keeps_its_side;
           "a detour stops 3 s off the line" >:: detour_is_bounded;
           "a detour ends at the leg's end point" >:: heads_for_the_end_point;
           "the line goes on from here" >:: goes_on_from_here;
           "along the stick" >::: List.map along_case along_cases;
           "turned stick" >::: List.map turned_case turned_cases;
         ])
