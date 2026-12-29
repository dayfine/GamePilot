(* Timed_walk, Island_trip and Game_restart: the recorded walks load, and the
   trips check the landmark at each end. The game is a list of places: each
   push, walk or press moves on to the next. *)

open OUnit2
open Matchers
module Walk = Octopath0_actions.Timed_walk
module Trip = Octopath0_actions.Island_trip
module Restart = Octopath0_actions.Game_restart
module Place = Octopath0_readers.Field_place

type button =
  (Wire.button
  [@printer fun out b -> Format.pp_print_string out (Wire.string_of_button b)])
[@@deriving show]

type act = Pushes_north | Walks | Presses of button
[@@deriving show { with_path = false }]

let nowhere : Place.t =
  { at_sea = false; can_land = false; boat = false; octopus_lookout = false }

let sea = { nowhere with at_sea = true }
let shore = { sea with can_land = true }
let cave = { nowhere with boat = true }
let lookout = { nowhere with octopus_lookout = true }

let fake_field places =
  let left = ref places and did = ref [] in
  let act what =
    did := what :: !did;
    match !left with _ :: (_ :: _ as later) -> left := later | _ -> ()
  in
  let await ~timeout_ms:_ holds =
    match !left with p :: _ when holds p -> Some p | _ -> None
  in
  let field : Place.t Octopath0_actions.Game_screen.game_steps =
    { await; press = (fun b -> act (Presses b)); wait = ignore; log = ignore }
  in
  (field, act, fun () -> List.rev !did)

let no_walks : Trip.walks = { to_octopus = []; to_boat = [] }

(* What was done, and how it ended. *)
let trip go places =
  let field, act, did = fake_field places in
  let steps : Trip.game_steps =
    {
      field;
      push_north = (fun _ -> act Pushes_north);
      walk = (fun _ -> act Walks);
    }
  in
  let ending = go steps no_walks in
  (did (), ending)

let restart ?(closes = Ok ()) places =
  let field, _, did = fake_field places in
  let steps : Restart.game_steps =
    { field; close_game = (fun () -> closes); start_game = (fun () -> Ok ()) }
  in
  let ending = Restart.run steps in
  (did (), ending)

let did acts = equal_to ~printer:[%show: act list] acts
let made_it (acts, run) _ = assert_that (run ()) (pair (did acts) is_ok)

let stops (acts, why) run _ =
  assert_that (run ())
    (pair (did acts) (is_error_and_holds (equal_to ~printer:Fun.id why)))

let number = equal_to ~printer:string_of_int

let refuses text why _ =
  assert_that (Walk.parse text)
    (is_error_and_holds (equal_to ~printer:Fun.id why))

let test_parses _ =
  assert_that
    (Walk.parse "# a walk\n30\t0.0\t1.0\t\n40\t-0.5\t0.5\tB\n")
    (is_ok_and_holds (all_of [ size_is 2; field Walk.duration_ms (number 70) ]))

let test_refuses_a_tilt_past_the_edge _ =
  assert_that (Walk.parse "30\t0\t2\t") is_error

let lasts ~ms ~presses =
  all_of
    [
      field Walk.duration_ms (number ms);
      field (fun legs -> List.length (Walk.commands legs)) (number presses);
    ]

let test_recorded_walks _ =
  assert_that (Trip.load_walks ())
    (is_ok_and_holds
       (all_of
          [
            field
              (fun (w : Trip.walks) -> w.to_octopus)
              (lasts ~ms:6136 ~presses:70);
            field
              (fun (w : Trip.walks) -> w.to_boat)
              (lasts ~ms:8514 ~presses:118);
          ]))

let timed_walk =
  [
    "reads legs" >:: test_parses;
    "refuses an unknown button" >:: refuses "30\t0\t1\tQ" "no button is named Q";
    "refuses a tilt past the edge" >:: test_refuses_a_tilt_past_the_edge;
    "refuses a line that is no leg"
    >:: refuses "fast\t0\t1\t" "not a leg: fast\t0\t1\t";
    "refuses an empty walk" >:: refuses "# nothing\n" "the walk has no legs";
    "the recorded walks load" >:: test_recorded_walks;
  ]

let to_octopus places () = trip Trip.to_octopus places
let to_ship places () = trip Trip.to_ship places
let a = Presses Wire.A

let island_trip =
  [
    "lands and walks to the octopus"
    >:: made_it
          ([ Pushes_north; a; Walks ], to_octopus [ sea; shore; cave; nowhere ]);
    "lands at once where it can"
    >:: made_it ([ a; Walks ], to_octopus [ shore; cave; nowhere ]);
    "does not start away from the ship"
    >:: stops ([], "the party is not on the ship") (to_octopus [ cave ]);
    "stops when it finds no place to land"
    >:: stops
          ( List.init 5 (fun _ -> Pushes_north),
            "the ship found no place to land" )
          (to_octopus [ sea ]);
    "stops when it does not land"
    >:: stops
          ([ a ], "the party did not land in the cave")
          (to_octopus [ shore; nowhere ]);
    "walks back aboard" >:: made_it ([ Walks ], to_ship [ lookout; sea ]);
    "presses A once more beside the boat"
    >:: made_it ([ Walks; a ], to_ship [ lookout; cave; sea ]);
    "stops when the walk back ends elsewhere"
    >:: stops
          ([ Walks ], "the walk back did not end on the ship")
          (to_ship [ lookout; nowhere ]);
    "stops when the party is not before the octopus"
    >:: stops
          ([], "the party is not back before the octopus after the battle")
          (to_ship [ nowhere ]);
  ]

let game_restart =
  [
    "presses A until the ship shows"
    >:: made_it
          ([ a; a; a ], fun () -> restart [ nowhere; nowhere; nowhere; sea ]);
    "stops when the game does not close"
    >:: stops ([], "HOME does not show") (fun () ->
            restart ~closes:(Error "HOME does not show") [ sea ]);
  ]

let () =
  run_test_tt_main
    ("trips"
    >::: [
           "timed_walk" >::: timed_walk;
           "island_trip" >::: island_trip;
           "game_restart" >::: game_restart;
         ])
