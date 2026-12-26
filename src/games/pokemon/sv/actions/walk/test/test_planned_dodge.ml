(* Sv_walk.Planned_dodge: one held turn from a wild Pokémon on the walk's way,
   none from one beside it, and back to the line. A fake walk runs as it is
   asked; the Pokémon are made-up boxes where the camera would show them. *)
open OUnit2
open Matchers
module Dodge = Sv_walk.Pokemon_dodge
module Planned = Sv_walk.Planned_dodge

let tilt = 14.
let radians = Sv_walk.Overworld_camera.radians

(* The box of one 0.2 tall that stands there, for the camera's geometry. *)
let shown (ahead, side) : Sv_readers.Overworld_pokemon.sighting =
  let v = Sv_walk.Tilted_camera.view ~tilt and p = radians tilt in
  let focal = Sv_rules.Camera_focal.full_hd_px and g = ahead +. v.behind in
  let depth = (g *. cos p) +. (v.height *. sin p) in
  let h = focal *. 0.2 /. depth in
  let feet_y = 540. +. (focal *. tan (Float.atan2 v.height g -. p)) in
  let x = 960. +. (focal *. side /. depth) in
  { x = x -. (h /. 2.); y = feet_y -. h; w = h; h; grass = 0.8 }

let nothing : Planned.picture =
  {
    t_ms = 0.;
    stick = (0., 1.);
    held = 0.;
    pokemon = [];
    marks = [];
    doubtful = [];
    curious = [];
    ground = { left_blocked = false; right_blocked = false };
    pack_width = None;
  }

let step_ms = 100.

type run = {
  walk : Dodge.t;
  plan : Planned.t;
  at_ms : float;
  turns : float list;  (** latest first *)
  dodged : float list;  (** those of [turns] made from a Pokémon *)
}

let wide : Sv_walk.Free_way.measured =
  { left_room = Some 2.; right_room = Some 2. }

let start walk =
  { walk; plan = Planned.calm; at_ms = 0.; turns = []; dodged = [] }

(* One picture, then [ms] of running as it asks. *)
let look ?(ms = step_ms) ?(tilt = tilt) ?(room = wide) run picture =
  let leg : Planned.leg = { tilt; room } and t_ms = run.at_ms in
  let held = match run.turns with deg :: _ -> deg | [] -> 0. in
  let plan =
    Planned.seen run.plan ~leg ~walk:run.walk { picture with t_ms; held }
  in
  let dodge = Planned.turn plan ~leg ~walk:run.walk ~t_ms in
  let deg =
    Option.value dodge ~default:(Planned.own_turn plan ~walk:run.walk)
  in
  let walk = Dodge.moved run.walk ~dt_ms:ms ~deg in
  {
    walk;
    plan = Planned.moved plan ~walk ~dt_ms:ms;
    at_ms = t_ms +. ms;
    turns = deg :: run.turns;
    dodged = Option.to_list dodge @ run.dodged;
  }

let picture ?ms ?room run places =
  look ?ms ?room run { nothing with pokemon = List.map shown places }

let ticks n = List.init n Fun.id

(* Past Pokémon standing at these places of a straight line, read [jitter] to
   the right of them: the run, and the least distance to one and the most off
   the line on the way. *)
let past ?(jitter = [| 0. |]) ?room ~n wilds =
  let one (run, gone, nearest, farthest) i =
    let off = Dodge.off_line run.walk in
    let places = List.map (fun (a, c) -> (a -. gone, c -. off)) wilds in
    let read (ahead, side) =
      if ahead > 0. then Some (ahead, side +. jitter.(i mod Array.length jitter))
      else None
    in
    let run = picture ?room run (List.filter_map read places) in
    let near = List.map (fun (a, c) -> Float.hypot a c) places in
    let gone =
      gone +. (cos (radians (List.hd run.turns)) *. step_ms /. 1000.)
    in
    ( run,
      gone,
      List.fold_left Float.min nearest near,
      Float.max farthest (Float.abs off) )
  in
  let run, _, nearest, farthest =
    List.fold_left one (start Dodge.on_line, 0., Float.infinity, 0.) (ticks n)
  in
  (run, nearest, farthest)

let dodges = List.filter (fun deg -> Float.abs deg >= 15.)
let at_least low = ge (module Float_ord) low
let at_most high = le (module Float_ord) high
let off_by_at_most far = field Float.abs (at_most far)
let off_line run = Dodge.off_line run.walk

(* The sides turned to, one after the other; straight on between two is none. *)
type side = Left | Right [@@deriving show]

let sides run =
  let add sides deg =
    let side = if deg > 0. then Right else Left in
    match sides with last :: _ when last = side -> sides | _ -> side :: sides
  in
  List.rev (List.fold_left add [] (List.rev (dodges run.dodged)))

let turned_to want =
  field sides (elements_are (List.map (equal_to ~printer:show_side) want))

let clear_of_it = at_least (Sv_walk.Dodge_ways.clearance -. 0.1)

let none_for_one_beside_the_way _ =
  let none wilds =
    let run, _, _ = past ~n:40 wilds in
    assert_that (dodges run.turns) is_empty
  in
  none [];
  none [ (1.8, 0.9); (2.2, -1.) ];
  none [ (3., 2.) ]

let passed_and_the_line_regained _ =
  let run, nearest, _ = past ~n:120 [ (3., 0.2) ] in
  assert_that run (turned_to [ Left ]);
  assert_that nearest clear_of_it;
  assert_that (off_line run) (off_by_at_most 0.1)

let one_turn_whatever_side_it_is_read _ =
  let jitter = [| 0.; 0.12; -0.1; 0.08; -0.12; 0.1 |] in
  let run, _, _ = past ~jitter ~n:26 [ (2.5, 0.) ] in
  assert_that run (field sides (size_is 1))

(* 0.7 a side: every turn stays in it, and one on the line is still passed. *)
let stays_in_its_room _ =
  let room = Sv_walk.Free_way.not_measured in
  let _, nearest, farthest = past ~room ~n:60 [ (2.6, -0.05); (5., 0.1) ] in
  assert_that farthest (at_most 0.75);
  assert_that nearest (at_least 0.5)

let only_the_other_side_is_free _ =
  let room : Sv_walk.Free_way.measured =
    { left_room = Some 1.; right_room = Some 0.2 }
  in
  let run, nearest, _ = past ~room ~n:40 [ (2.6, -0.1) ] in
  assert_that run (turned_to [ Left ]);
  assert_that nearest (at_least 0.5)

let two_are_passed_on_one_side _ =
  let run, nearest, _ = past ~n:35 [ (2.5, 0.4); (2.5, -0.4) ] in
  assert_that run (field sides (size_is 1));
  assert_that nearest (at_least (Sv_walk.Dodge_ways.clearance -. 0.15))

(* A Pokémon that stands to the right, read half a second of running farther to
   the right from the [jump]th look on: a second one to the tracks. *)
let read_as_two ~side ~jump =
  let look (run, gone) i =
    let read = if i >= jump then 0.5 else 0. in
    let place = (2.4 -. gone, side +. read -. off_line run) in
    let run = picture ~ms:33. run [ place ] in
    (picture ~ms:267. run [ place ], gone +. 0.3)
  in
  fst (List.fold_left look (start Dodge.on_line, 0.) (ticks 7))

let never_across_one_read_as_two _ =
  let runs =
    List.concat_map
      (fun side ->
        List.map (fun jump -> read_as_two ~side ~jump) [ 3; 4; 5; 6 ])
      [ 0.1; 0.2; 0.3; 0.4; 0.5 ]
  in
  assert_that runs
    (each (field (fun r -> List.length (sides r)) (le (module Int_ord) 1)))

(* A picture every 200 ms: 2.58 s away is in reach and 2.73 s is not, and the
   turn made at the first is kept. *)
let held_while_the_distance_wobbles _ =
  let see run (ahead, side) =
    let shown run = [ (ahead, side -. off_line run) ] in
    let run = picture run (shown run) in
    picture run (shown run)
  in
  let after = List.fold_left see (start Dodge.on_line) in
  let coming = [ (3.1, -0.2); (2.91, -0.21); (2.58, -0.22) ]
  and near = [ (2.73, -0.25); (2.07, -0.23); (1.69, -0.22); (1.34, -0.21) ] in
  assert_that (after coming) (turned_to [ Right ]);
  let made = List.length (dodges (after coming).dodged) in
  let on = after (coming @ near) in
  assert_that on (turned_to [ Right ]);
  assert_that
    (List.length (dodges on.dodged))
    (ge (module Int_ord) (made + (2 * List.length near) - 1))

(* The wobble in the distance of one that stands far to the left is no speed
   toward the walk. *)
let far_to_the_side =
  [
    [ (4.64, -2.35); (4.63, -2.51); (4.4, -2.5); (4.2, -2.6); (2.98, -2.45) ]
    @ [ (3.17, -2.12); (2.14, -1.71); (1.74, -1.61) ];
    [ (4.84, -1.52); (4.32, -1.47); (3.89, -1.43); (3.39, -1.38) ]
    @ [ (3.09, -1.36); (2.68, -1.33); (2.37, -1.29); (1.98, -1.26) ];
  ]

let none_for_one_far_to_the_side _ =
  let see run place =
    let once run ms = picture ~ms run [ place ] in
    List.fold_left once run [ 1.; 1.; 198. ]
  in
  let turns read = (List.fold_left see (start Dodge.on_line) read).turns in
  assert_that (List.concat_map turns far_to_the_side) (each (float_equal 0.))

(* A boulder 0.6 to the right of the line, a Pokémon a little left of the line:
   the turn that clears it on the right runs into the boulder. *)
let not_into_a_boulder _ =
  let boulder : Dodge.pokemon list =
    [ { ahead = 1.; side = 0.6 }; { ahead = 1.3; side = 0.7 } ]
  in
  let one run i =
    let gone = float_of_int i *. step_ms /. 1000. in
    picture run [ (1.6 -. gone, -0.1 -. off_line run) ]
  in
  assert_that
    (List.fold_left one
       (start (Dodge.seen_rocks Dodge.on_line boulder))
       (ticks 6))
    (turned_to [ Left ])

(* A swap of sticks in a bend left the camera 12 degrees round too far. *)
let back_to_its_line_whatever_took_it_off _ =
  let line = Dodge.on_path (Sv_nav.Recorded_path.straight ~length:20.) in
  let walk = Dodge.moved line ~camera_turn:12. ~dt_ms:step_ms ~deg:0. in
  let off run _ =
    let run = picture run [] in
    (run, off_line run)
  in
  let _, offs = List.fold_left_map off (start walk) (ticks 100) in
  assert_that offs (each (off_by_at_most 0.4))

(* At the end of the free ground beside a Pokémon that runs with the walk; its
   place beside the line is corrected by a few hundredths a picture. *)
let along_the_edge_of_its_room _ =
  let room : Sv_walk.Free_way.measured =
    { left_room = Some 0.7; right_room = Some 0.7 }
  in
  let one run i =
    let run = picture ~ms:300. ~room run [ (1.2, 0.3) ] in
    let deg = if i mod 4 < 2 then 90. else -90. in
    { run with walk = Dodge.moved run.walk ~dt_ms:50. ~deg }
  in
  let run = List.fold_left one (start Dodge.on_line) (ticks 40) in
  let times_out (n, last) deg =
    ((if deg <= -15. && last > -15. then n + 1 else n), deg)
  in
  assert_that
    (fst (List.fold_left times_out (0, 0.) (List.rev run.turns)))
    (equal_to ~printer:string_of_int 1)

(* A walk that stands, its stick at rest, has no way to turn from. *)
let none_while_it_stands _ =
  let turns stick =
    let pokemon = [ shown (1.5, 0.) ] in
    let one run _ = look run { nothing with stick; pokemon } in
    dodges (List.fold_left one (start Dodge.on_line) (ticks 15)).turns
  in
  assert_that (turns (0., 1.)) (not_ is_empty);
  assert_that (turns (0., 0.)) is_empty

(* One in view far from the way changes nothing of how a bend is run. *)
let a_bend_is_run_as_without_any _ =
  let bend = Sv_nav.Recorded_path.of_points [ (0., 0.); (2., 0.); (4., 2.) ] in
  let run places =
    let one run _ = picture run places in
    (List.fold_left one (start (Dodge.on_path bend)) (ticks 40)).turns
  in
  assert_that
    (run [ (3.7, -2.5) ])
    (elements_are (List.map float_equal (run [])))

let no_steep_turn_at_the_lines_end _ =
  let line = Dodge.on_path (Sv_nav.Recorded_path.straight ~length:3.) in
  let near = List.init 5 (fun i -> (2. -. (0.1 *. float_of_int i), 0.1)) in
  let run = List.fold_left (fun r p -> picture r [ p ]) (start line) near in
  (* The turns made on the way back, once within 0.3 of the line. *)
  let last run _ =
    let off = Float.abs (off_line run) and made = List.length run.dodged in
    let run = picture run [] in
    let own = List.length run.dodged = made in
    (run, if own && off <= 0.3 then List.hd run.turns else 0.)
  in
  assert_that run.dodged (not_ is_empty);
  assert_that
    (snd (List.fold_left_map last run (ticks 24)))
    (each (off_by_at_most 10.))

let none_from_one_far_off_that_left _ =
  let one run i =
    let ahead = 4.6 -. (0.2 *. float_of_int i) in
    picture run (if i < 7 then [ (ahead, 0.1) ] else [])
  in
  let run = List.fold_left one (start Dodge.on_line) (ticks 15) in
  assert_that (dodges run.dodged) is_empty

(* Where a Pokémon may first be read, ahead and right. If it stands there the
   walk must pass it, farther than the 0.25 at which a battle starts. *)
let first_read =
  [ (1.09, -0.68); (2.02, 1.19); (1.08, 0.09); (1.17, 0.26); (0.93, -1.07) ]
  @ [ (1.6, 0.25); (2.86, -0.21); (2.13, 0.82); (1.68, 0.32); (1.54, -0.05) ]
  @ [ (1.53, -0.15); (2.0, 0.6); (1.4, 0.5); (1.5, 0.4); (1.2, -0.2) ]

let passed_wherever_first_read _ =
  let nearest place =
    let _, nearest, _ = past ~n:40 [ place ] in
    nearest
  in
  assert_that (List.map nearest first_read) (each (at_least 0.35))

(* About 1 ahead all the time: it runs off a little slower than the walk, which
   would catch it up. *)
let from_one_that_runs_ahead _ =
  let ahead = [ 1.08; 0.98; 0.95; 1.02; 1.; 0.92; 0.94; 0.96; 0.96; 0.98 ] in
  let see run ahead = picture ~ms:200. run [ (ahead, 0.12) ] in
  let run = List.fold_left see (start Dodge.on_line) ahead in
  assert_that (dodges run.dodged) (not_ is_empty)

let believed run = List.length (Planned.believed run.plan ~walk:run.walk)
let count n = equal_to ~printer:string_of_int n

(* Many readings of one picture are one sighting. *)
let one_picture_is_not_believed _ =
  let one run _ = picture ~ms:1. run [ (1.2, 0.) ] in
  let run = List.fold_left one (start Dodge.on_line) (ticks 5) in
  assert_that (believed run) (count 0);
  assert_that run.dodged is_empty

(* Gone behind the subtitles: not read any more, but something is still where
   it stood. *)
let kept_while_something_is_there _ =
  let after ~still =
    let one run i =
      let there = [ shown (2. -. (step_ms /. 1000. *. float_of_int i), 0.7) ] in
      look run
        (if i < 8 then { nothing with pokemon = there }
         else { nothing with doubtful = (if still then there else []) })
    in
    List.fold_left one (start Dodge.on_line) (ticks 18)
  in
  assert_that (believed (after ~still:true)) (count 1);
  assert_that (believed (after ~still:false)) (count 0)

let nothing_from_doubtful_ones _ =
  let doubtful = [ shown (1.5, 0.) ] in
  let one run _ = look run { nothing with doubtful } in
  let run = List.fold_left one (start Dodge.on_line) (ticks 10) in
  assert_that run.dodged is_empty

(* A "!" over one near: run from, but not on a way the camera does not show. *)
let from_a_mark_in_view _ =
  let near = shown (1., 0.2) in
  let mark : Sv_readers.Alert_mark.mark =
    { x = near.x; y = near.y -. 40.; w = 20.; h = 40.; solid = 0.9; ring = 0.9 }
  in
  let one stick run _ =
    look ~ms:50. run
      { nothing with stick; pokemon = [ near ]; marks = [ mark ] }
  in
  let turned stick =
    let run = List.fold_left (one stick) (start Dodge.on_line) (ticks 5) in
    Planned.escaping run.plan ~t_ms:200.
  in
  let is want = equal_to ~printer:string_of_bool want in
  assert_that (turned (0., 1.)) (is true);
  assert_that (turned (0., -1.)) (is false)

(* In the middle of a dodge, with the camera 12 degrees off where it began, the
   walk takes up a line that begins where it is: what it knows stays where it
   was from the player, and it runs the way it did. *)
let a_new_line_keeps_what_is_known _ =
  let turned = Dodge.moved Dodge.on_line ~camera_turn:12. ~dt_ms:0. ~deg:0. in
  let see run i =
    let gone = float_of_int i *. step_ms /. 1000. in
    picture run [ (1.6 -. gone, 0.1) ]
  in
  let run = List.fold_left see (start turned) (ticks 4) in
  let walk = Dodge.on_line in
  let plan = Planned.on_new_line run.plan ~from:run.walk ~walk ~turn:7. in
  let near v = float_equal ~epsilon:0.001 v in
  let at (p : Sv_walk.Overworld_camera.pokemon) =
    all_of
      [
        field
          (fun (q : Sv_walk.Overworld_camera.pokemon) -> q.ahead)
          (near p.ahead);
        field
          (fun (q : Sv_walk.Overworld_camera.pokemon) -> q.side)
          (near p.side);
      ]
  in
  let before = Planned.believed run.plan ~walk:run.walk in
  assert_that before (size_is 1);
  assert_that (Planned.believed plan ~walk) (elements_are (List.map at before));
  let leg : Planned.leg = { tilt; room = wide } and t_ms = run.at_ms in
  let turn plan walk = Planned.turn plan ~leg ~walk ~t_ms in
  let held = Option.value (turn run.plan run.walk) ~default:0. in
  assert_that (Float.abs held) (at_least 15.);
  assert_that (turn plan walk) (is_some_and (near (held +. 7.)))

let () =
  run_test_tt_main
    ("Sv_walk.Planned_dodge"
    >::: [
           "none for one beside the way" >:: none_for_one_beside_the_way;
           "none for one far to the side" >:: none_for_one_far_to_the_side;
           "passed, and the line regained" >:: passed_and_the_line_regained;
           "one turn, whatever side it is read"
           >:: one_turn_whatever_side_it_is_read;
           "held while the distance wobbles" >:: held_while_the_distance_wobbles;
           "stays in its room" >:: stays_in_its_room;
           "only the other side is free" >:: only_the_other_side_is_free;
           "two are passed on one side" >:: two_are_passed_on_one_side;
           "never across one read as two" >:: never_across_one_read_as_two;
           "not into a boulder" >:: not_into_a_boulder;
           "back to its line, whatever took it off"
           >:: back_to_its_line_whatever_took_it_off;
           "along the edge of its room" >:: along_the_edge_of_its_room;
           "none while it stands" >:: none_while_it_stands;
           "a bend is run as without any" >:: a_bend_is_run_as_without_any;
           "no steep turn at the line's end" >:: no_steep_turn_at_the_lines_end;
           "none from one far off that left" >:: none_from_one_far_off_that_left;
           "passed wherever it is first read" >:: passed_wherever_first_read;
           "from one that runs ahead" >:: from_one_that_runs_ahead;
           "one picture is not believed" >:: one_picture_is_not_believed;
           "kept while something is there" >:: kept_while_something_is_there;
           "nothing from doubtful ones" >:: nothing_from_doubtful_ones;
           "from a mark in view" >:: from_a_mark_in_view;
           "a new line keeps what is known" >:: a_new_line_keeps_what_is_known;
         ])
