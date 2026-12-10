(* Box_hand: the hand's moves as pret's HandleInput_* give them, shortest paths
   (the wrap LEFT from the first slot, START up to the title, the buttons under
   the grid), the avoided slot never stepped on, and every path of every pair
   checked against an independent all-pairs distance and replayed. *)

open OUnit2
open Matchers
open Frlg_actions
module H = Box_hand

let show_presses ps = String.concat " " (List.map Wire.string_of_button ps)
let presses_are want got = assert_that got (equal_to ~printer:show_presses want)

let ok_path ?start ?avoid from to_ =
  match H.path ?start ?avoid ~from ~to_ () with
  | Ok ps -> ps
  | Error e -> assert_failure e

let all_spots =
  (H.Title :: List.init H.slots (fun p -> H.Slot p))
  @ [ H.Button 0; H.Button 1 ]

(* Replays [ps] from [from]: the spots stepped on after each press, or a
   failure for a press that does not move the hand. *)
let replay from ps =
  let rec go at acc = function
    | [] -> List.rev acc
    | p :: rest -> (
        match H.step at p with
        | Some next -> go next (next :: acc) rest
        | None ->
            assert_failure
              (Printf.sprintf "%s does not move the hand from %s"
                 (Wire.string_of_button p) (H.spot_to_string at)))
  in
  go from [] ps

let ends_at from ps = List.fold_left (fun _ s -> s) from (replay from ps)

(* Bellman-Ford style relaxation over [H.step]: the distance from [from] to
   every spot, with or without START. *)
let distances ~start from =
  let moves =
    [ Wire.Up; Wire.Down; Wire.Left; Wire.Right ]
    @ if start then [ Wire.Start ] else []
  in
  let dist = Hashtbl.create 33 in
  Hashtbl.replace dist from 0;
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun s ->
        match Hashtbl.find_opt dist s with
        | None -> ()
        | Some d ->
            List.iter
              (fun m ->
                match H.step s m with
                | Some n
                  when Option.fold ~none:true
                         ~some:(fun e -> d + 1 < e)
                         (Hashtbl.find_opt dist n) ->
                    Hashtbl.replace dist n (d + 1);
                    changed := true
                | _ -> ())
              moves)
      all_spots
  done;
  dist

let step_cases =
  [
    ( "UP from the top row is the title, DOWN from the title slot 2" >:: fun _ ->
      assert_that (H.step (H.Slot 4) Wire.Up) (equal_to (Some H.Title));
      assert_that (H.step H.Title Wire.Down) (equal_to (Some (H.Slot 2))) );
    ( "DOWN from the bottom row is the button under its half" >:: fun _ ->
      assert_that (H.step (H.Slot 26) Wire.Down) (equal_to (Some (H.Button 0)));
      assert_that (H.step (H.Slot 27) Wire.Down) (equal_to (Some (H.Button 1)))
    );
    ( "UP from the buttons is slot 24 or 29" >:: fun _ ->
      assert_that (H.step (H.Button 0) Wire.Up) (equal_to (Some (H.Slot 24)));
      assert_that (H.step (H.Button 1) Wire.Up) (equal_to (Some (H.Slot 29))) );
    ( "LEFT and RIGHT on the title change the box, not the hand" >:: fun _ ->
      assert_that (H.step H.Title Wire.Left) (equal_to None);
      assert_that (H.step H.Title Wire.Right) (equal_to None) );
  ]

let path_cases =
  [
    ( "slot 1 to slot 6 (0 to 5) is one LEFT" >:: fun _ ->
      presses_are [ Wire.Left ] (ok_path (H.Slot 0) (H.Slot 5)) );
    ( "wraps both ways in a row" >:: fun _ ->
      presses_are [ Wire.Right ] (ok_path (H.Slot 11) (H.Slot 6));
      presses_are [ Wire.Left; Wire.Left ] (ok_path (H.Slot 13) (H.Slot 17)) );
    ( "title to slots" >:: fun _ ->
      presses_are [ Wire.Down ] (ok_path H.Title (H.Slot 2));
      presses_are [ Wire.Up; Wire.Up ] (ok_path H.Title (H.Slot 24));
      presses_are [ Wire.Up; Wire.Up; Wire.Left ] (ok_path H.Title (H.Slot 29))
    );
    ( "slot to title: START is one press, UP on a tie" >:: fun _ ->
      presses_are [ Wire.Start ] (ok_path (H.Slot 29) H.Title);
      presses_are [ Wire.Up ] (ok_path (H.Slot 3) H.Title);
      presses_are [ Wire.Down; Wire.Down ]
        (ok_path ~start:false (H.Slot 29) H.Title) );
    ( "buttons" >:: fun _ ->
      presses_are [ Wire.Left ] (ok_path (H.Button 0) (H.Button 1));
      presses_are [ Wire.Down ] (ok_path (H.Button 1) H.Title);
      presses_are [ Wire.Up ] (ok_path H.Title (H.Button 0)) );
    ( "Box 3: to slot 0 itself, and never over it on the way" >:: fun _ ->
      presses_are
        [ Wire.Down; Wire.Left; Wire.Left ]
        (ok_path ~avoid:[ 0 ] H.Title (H.Slot 0));
      presses_are [ Wire.Start ] (ok_path ~avoid:[ 0 ] (H.Slot 6) H.Title);
      presses_are
        [ Wire.Left; Wire.Up; Wire.Up ]
        (ok_path ~start:false ~avoid:[ 0 ] (H.Slot 6) H.Title);
      presses_are [ Wire.Up; Wire.Right ] (ok_path (H.Slot 6) (H.Slot 1));
      presses_are [ Wire.Right; Wire.Up ]
        (ok_path ~avoid:[ 0 ] (H.Slot 6) (H.Slot 1)) );
    ( "a spot off the screen or walled off fails" >:: fun _ ->
      assert_that
        (H.path ~from:H.Title ~to_:(H.Slot 30) ())
        (equal_to (Error "slot 30 is not on the box screen"));
      let others = List.filter (( <> ) 14) (List.init H.slots Fun.id) in
      assert_that
        (Result.is_error
           (H.path ~avoid:others ~from:H.Title ~to_:(H.Slot 14) ()))
        (equal_to true) );
  ]

(* Every pair, with and without START, avoiding nothing or any one slot: the
   path is as short as the all-pairs distance (without [avoid]) allows, never
   presses LEFT or RIGHT on the title, ends at [to_], and steps on the avoided
   slot only as its end. *)
let check_pair ~start ~avoid dist from to_ =
  let ps = ok_path ~start ~avoid from to_ in
  let where = H.spot_to_string from ^ " -> " ^ H.spot_to_string to_ in
  if avoid = [] then
    assert_equal ~msg:where ~printer:string_of_int (Hashtbl.find dist to_)
      (List.length ps);
  assert_equal ~msg:where ~printer:H.spot_to_string to_ (ends_at from ps);
  let stops = replay from ps in
  let crossed = List.filteri (fun i _ -> i < List.length stops - 1) stops in
  List.iter
    (fun s ->
      match s with
      | H.Slot p when List.mem p avoid -> assert_failure (where ^ " crosses it")
      | _ -> ())
    crossed

let exhaustive start avoid =
  List.iter
    (fun from ->
      let dist = distances ~start from in
      List.iter (check_pair ~start ~avoid dist from) all_spots)
    all_spots

let exhaustive_cases =
  [
    ( "every pair is a shortest path, replayed to its end" >:: fun _ ->
      exhaustive true [];
      exhaustive false [] );
    ( "every pair avoiding any one slot" >:: fun _ ->
      List.iter
        (fun p ->
          exhaustive true [ p ];
          exhaustive false [ p ])
        (List.init H.slots Fun.id) );
  ]

let () =
  run_test_tt_main ("box hand" >::: step_cases @ path_cases @ exhaustive_cases)
