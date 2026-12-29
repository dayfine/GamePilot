(* Timed_walk, Island_trip and Game_restart: the recorded walks load, and the
   trips check the landmark at each end. *)

module Walk = Octopath0_actions.Timed_walk
module Trip = Octopath0_actions.Island_trip
module Restart = Octopath0_actions.Game_restart
module Place = Octopath0_readers.Field_place

let case name input expectation = { Table_test.name; input; expectation }

let nowhere : Place.t =
  { at_sea = false; can_land = false; boat = false; octopus_lookout = false }

let sea = { nowhere with at_sea = true }
let shore = { sea with can_land = true }
let cave = { nowhere with boat = true }
let lookout = { nowhere with octopus_lookout = true }

(* A field where each push, walk or A moves on to the next place; the trace
   lists them. *)
let fake_field places =
  let left = ref places and trace = Buffer.create 64 in
  let act what =
    Buffer.add_string trace (what ^ " ");
    match !left with _ :: (_ :: _ as later) -> left := later | _ -> ()
  in
  let await ~timeout_ms:_ holds =
    match !left with p :: _ when holds p -> Some p | _ -> None
  in
  let field : Place.t Octopath0_actions.Game_screen.game_steps =
    {
      await;
      press = (fun b -> act (Wire.string_of_button b));
      wait = ignore;
      log = ignore;
    }
  in
  (field, act, trace)

let result_text = function Ok () -> "ok" | Error why -> why
let no_walks : Trip.walks = { to_octopus = []; to_boat = [] }

let trip go places () =
  let field, act, trace = fake_field places in
  let steps : Trip.game_steps =
    { field; push_north = (fun _ -> act "push"); walk = (fun _ -> act "walk") }
  in
  let r = go steps no_walks in
  Buffer.contents trace ^ result_text r

let restart ?(closes = Ok ()) places () =
  let field, _, trace = fake_field places in
  let steps : Restart.game_steps =
    { field; close_game = (fun () -> closes); start_game = (fun () -> Ok ()) }
  in
  let r = Restart.run steps in
  Buffer.contents trace ^ result_text r

let parsed text () =
  match Walk.parse text with
  | Ok legs ->
      Printf.sprintf "%d legs, %d ms" (List.length legs) (Walk.duration_ms legs)
  | Error why -> why

let walks_text () =
  match Trip.load_walks () with
  | Error why -> why
  | Ok w ->
      let text legs =
        Printf.sprintf "%d ms in %d presses" (Walk.duration_ms legs)
          (List.length (Walk.commands legs))
      in
      text w.to_octopus ^ ", " ^ text w.to_boat

let () =
  Table_test.run "timed_walk"
    [
      case "reads legs"
        (parsed "# a walk\n30\t0.0\t1.0\t\n40\t-0.5\t0.5\tB\n")
        "2 legs, 70 ms";
      case "refuses an unknown button" (parsed "30\t0\t1\tQ")
        "no button is named Q";
      case "refuses a tilt past the edge" (parsed "30\t0\t2\t")
        (match Wire.stick 0. 2. with Ok _ -> "" | Error e -> e);
      case "refuses a line that is no leg" (parsed "fast\t0\t1\t")
        "not a leg: fast\t0\t1\t";
      case "refuses an empty walk" (parsed "# nothing\n") "the walk has no legs";
      case "the recorded walks load" walks_text
        "6136 ms in 70 presses, 8514 ms in 118 presses";
    ];
  Table_test.run "island_trip"
    [
      case "lands and walks to the octopus"
        (trip Trip.to_octopus [ sea; shore; cave; nowhere ])
        "push A walk ok";
      case "lands at once where it can"
        (trip Trip.to_octopus [ shore; cave; nowhere ])
        "A walk ok";
      case "does not start away from the ship"
        (trip Trip.to_octopus [ cave ])
        "the party is not on the ship";
      case "stops when it finds no place to land"
        (trip Trip.to_octopus [ sea ])
        "push push push push push the ship found no place to land";
      case "stops when it does not land"
        (trip Trip.to_octopus [ shore; nowhere ])
        "A the party did not land in the cave";
      case "walks back aboard" (trip Trip.to_ship [ lookout; sea ]) "walk ok";
      case "presses A once more beside the boat"
        (trip Trip.to_ship [ lookout; cave; sea ])
        "walk A ok";
      case "stops when the walk back ends elsewhere"
        (trip Trip.to_ship [ lookout; nowhere ])
        "walk the walk back did not end on the ship";
      case "stops when the party is not before the octopus"
        (trip Trip.to_ship [ nowhere ])
        "the party is not back before the octopus after the battle";
    ];
  Table_test.run "game_restart"
    [
      case "presses A until the ship shows"
        (restart [ nowhere; nowhere; nowhere; sea ])
        "A A A ok";
      case "stops when the game does not close"
        (restart ~closes:(Error "HOME does not show") [ sea ])
        "HOME does not show";
    ]
