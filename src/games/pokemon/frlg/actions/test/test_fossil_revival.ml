(* Fossil_revival: the fossil's list row, the run's order of steps on fake
   game_steps (each a recorded word), and the room legs of Fossil_revival_steps
   walked on pret's experiment room (data/layouts/
   CinnabarIsland_PokemonLab_ExperimentRoom, collision only: '#' a wall), a
   tap into a wall or the doctor taking no step. *)

open OUnit2
open Matchers
open Frlg_actions
module D = Grid_geometry.Direction

type end_ = Fossil_revival.end_ =
  | Revived
  | Already_handed_over
  | Count_unread
  | Doctor_not_found
  | Doctor_not_held
[@@deriving show]

let is_end e = equal_to ~printer:show_end_ e
let is_steps s = equal_to ~printer:(String.concat ", ") s

(* Fake steps: [counts] the bag, [answers] whether the doctor talks on each
   approach in turn; every step recorded by name. *)
let fake ~held ~counts ~answers =
  let calls = ref [] and answers = ref answers in
  let call name = calls := name :: !calls in
  let steps : Fossil_revival.game_steps =
    {
      fossil_count =
        (fun item ->
          call ("count " ^ item);
          List.assoc_opt item counts);
      door_round_trip = (fun () -> call "door");
      to_doctor = (fun () -> call "to doctor");
      doctor_talks =
        (fun () ->
          call "A";
          match !answers with
          | a :: rest ->
              answers := rest;
              a
          | [] -> false);
      hand_over = (fun ~row -> call (Printf.sprintf "hand over row %d" row));
      back_to_mat = (fun () -> call "to mat");
      hold_doctor =
        (fun () ->
          call "hold";
          held);
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !calls)

let run ?(held = true) ~counts ~answers fossil =
  let steps, calls = fake ~held ~counts ~answers in
  let end_ = Fossil_revival.run steps ~fossil in
  (end_, calls ())

(* The hand-over the steps recorded, if any. *)
let handed calls = List.find_opt (String.starts_with ~prefix:"hand over") calls

let run_tests =
  [
    ( "a helix fossil: handed over on row 0, out and back, to the doctor"
    >:: fun _ ->
      let end_, calls =
        run ~counts:[ ("helix-fossil", 1) ] ~answers:[ true ] "helix-fossil"
      in
      assert_that end_ (is_end Revived);
      assert_that calls
        (is_steps
           [
             "count helix-fossil";
             "door";
             "to doctor";
             "A";
             "hand over row 0";
             "to mat";
             "door";
             "to doctor";
             "hold";
           ]) );
    ( "revived, but the doctor not shut in: its own failure" >:: fun _ ->
      let end_, _ =
        run ~held:false
          ~counts:[ ("helix-fossil", 1) ]
          ~answers:[ true ] "helix-fossil"
      in
      assert_that
        (Fossil_revival.failure_code end_)
        (equal_to (Some "fossil_doctor_not_held")) );
    ( "old amber with a dome fossil held: row 1" >:: fun _ ->
      let _, calls =
        run
          ~counts:[ ("old-amber", 1); ("helix-fossil", 0); ("dome-fossil", 1) ]
          ~answers:[ true ] "old-amber"
      in
      assert_that (handed calls) (equal_to (Some "hand over row 1")) );
    ( "old amber alone: row 0" >:: fun _ ->
      let _, calls =
        run
          ~counts:[ ("old-amber", 1); ("helix-fossil", 0); ("dome-fossil", 0) ]
          ~answers:[ true ] "old-amber"
      in
      assert_that (handed calls) (equal_to (Some "hand over row 0")) );
    ( "no fossil in the bag: taken as handed over, nothing pressed" >:: fun _ ->
      let end_, calls =
        run
          ~counts:[ ("kabuto", 0); ("dome-fossil", 0) ]
          ~answers:[] "dome-fossil"
      in
      assert_that (end_, calls)
        (equal_to (Already_handed_over, [ "count dome-fossil" ])) );
    ( "a count that does not read: nothing pressed" >:: fun _ ->
      let end_, calls = run ~counts:[] ~answers:[] "helix-fossil" in
      assert_that (end_, calls)
        (equal_to (Count_unread, [ "count helix-fossil" ])) );
    ( "the doctor away from his desk: back to the mat and out again" >:: fun _ ->
      let end_, calls =
        run
          ~counts:[ ("helix-fossil", 1) ]
          ~answers:[ false; true ] "helix-fossil"
      in
      assert_that end_ (is_end Revived);
      assert_that
        (List.filteri (fun i _ -> i < 8) calls)
        (is_steps
           [
             "count helix-fossil";
             "door";
             "to doctor";
             "A";
             "to mat";
             "door";
             "to doctor";
             "A";
           ]) );
    ( "the doctor never at his desk: fails after three approaches" >:: fun _ ->
      let end_, calls =
        run ~counts:[ ("helix-fossil", 1) ] ~answers:[] "helix-fossil"
      in
      assert_that end_ (is_end Doctor_not_found);
      assert_that
        (List.length (List.filter (String.equal "A") calls))
        (equal_to ~printer:string_of_int Fossil_revival.max_tries) );
  ]

let row_tests =
  [
    ( "a Mt. Moon fossil is always row 0" >:: fun _ ->
      assert_that
        (Fossil_revival.choice_row ~fossil:"dome-fossil"
           ~mt_moon_fossil_held:true)
        (equal_to ~printer:string_of_int 0) );
    ( "omanyte is revived from the helix fossil" >:: fun _ ->
      assert_that
        (Fossil_revival.fossil_of "omanyte")
        (equal_to (Some "helix-fossil")) );
    ( "hitmonchan is revived from no fossil" >:: fun _ ->
      assert_that (Fossil_revival.fossil_of "hitmonchan") is_none );
  ]

(* pret's experiment room (15x11), '#' a wall. *)
let room =
  [|
    "###############";
    "###############";
    "............##.";
    "#............##";
    "#.###..##......";
    ".......##..###.";
    ".......##..###.";
    "..###......###.";
    "...............";
    "...............";
    "###############";
  |]

let mat = (7, 9)

(* The room's other person, who never moves: the in-game trader at (11, 8)
   (Garett in pret's CinnabarIsland_PokemonLab_ExperimentRoom object
   events). *)
let trader = (11, 8)

let step (x, y) = function
  | D.North -> (x, y - 1)
  | D.South -> (x, y + 1)
  | D.East -> (x + 1, y)
  | D.West -> (x - 1, y)

(* The legs walked from [start], with the doctor standing at [doctor]. *)
let walk ~doctor start legs =
  let free ((x, y) as p) =
    y >= 0
    && y < Array.length room
    && x >= 0 && x < 15
    && room.(y).[x] = '.'
    && p <> doctor && p <> trader
  in
  List.fold_left
    (fun at (leg : Room_legs.leg) ->
      let rec go at n =
        if n = 0 then at
        else
          let next = step at leg.direction in
          go (if free next then next else at) (n - 1)
      in
      go at leg.tiles)
    start legs

let show_tile (x, y) = Printf.sprintf "(%d, %d)" x y
let is_tile t = equal_to ~printer:show_tile t
let desk = (12, 3)

let legs_tests =
  [
    ( "from the mat to west of the desk" >:: fun _ ->
      assert_that
        (walk ~doctor:desk mat Fossil_revival_steps.to_doctor_legs)
        (is_tile (11, 3)) );
    ( "with the doctor west of his desk: bumped, facing him from (10, 3)"
    >:: fun _ ->
      assert_that
        (walk ~doctor:(11, 3) mat Fossil_revival_steps.to_doctor_legs)
        (is_tile (10, 3)) );
    ( "at the desk: A with no tap first, then a turn north, then south"
    >:: fun _ ->
      assert_that
        (List.map
           (List.map (fun (l : Room_legs.leg) -> (D.name l.direction, l.tiles)))
           Fossil_revival_steps.doctor_side_legs)
        (equal_to [ []; [ (D.name D.North, 0) ]; [ (D.name D.South, 0) ] ]) );
    ( "back to the mat from (11, 3)" >:: fun _ ->
      assert_that
        (walk ~doctor:desk (11, 3) Fossil_revival_steps.back_to_mat_legs)
        (is_tile mat) );
    ( "back to the mat from (10, 3)" >:: fun _ ->
      assert_that
        (walk ~doctor:(11, 3) (10, 3) Fossil_revival_steps.back_to_mat_legs)
        (is_tile mat) );
    ( "the door's legs: south through the mat, north back" >:: fun _ ->
      assert_that
        (List.map
           (fun (l : Room_legs.leg) -> (D.name l.direction, l.tiles))
           Fossil_revival_steps.door_legs)
        (equal_to [ (D.name D.South, 1); (D.name D.North, 1) ]) );
  ]

(* Doctor_hold with a doctor who walks a tile, or stays, at each of the
   player's steps and waits: [path] his tiles in turn, the last one kept; he
   never walks onto the player. *)
let hold path =
  let player = ref (11, 3) and path = ref path in
  let doctor () = List.hd !path in
  let walks () =
    match !path with
    | _ :: next :: rest when next <> !player -> path := next :: rest
    | _ -> ()
  in
  let step_player direction =
    let next = walk ~doctor:(doctor ()) !player [ Room_legs.leg direction 1 ] in
    let moved = next <> !player in
    player := next;
    walks ();
    Some moved
  in
  let held = Doctor_hold.hold { step = step_player; wait = walks } in
  (held, !player, doctor ())

let hold_tests =
  [
    ( "he comes to (11, 3), then north: shut in at (11, 2)" >:: fun _ ->
      assert_that
        (hold [ desk; (11, 3); (11, 3); (11, 2) ])
        (equal_to (true, (11, 3), (11, 2))) );
    ( "he goes back east first: the player follows into the corner and waits \
       again"
    >:: fun _ ->
      assert_that
        (hold [ desk; (11, 3); desk; desk; desk; desk; desk; (11, 3); (11, 2) ])
        (equal_to (true, (11, 3), (11, 2))) );
    ( "he never comes: given up" >:: fun _ ->
      let held, _, _ = hold [ desk ] in
      assert_that held (equal_to false) );
    ( "a step that does not read: given up" >:: fun _ ->
      assert_that
        (Doctor_hold.hold { step = (fun _ -> None); wait = ignore })
        (equal_to false) );
  ]

let () =
  run_test_tt_main
    ("fossil_revival" >::: run_tests @ row_tests @ legs_tests @ hold_tests)
