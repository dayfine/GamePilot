(* Whole walks along places (Sv_dodging.Place_way): in the simulated overworld,
   then the pictures and sticks of two console walks (walk_places.json), where the
   ways must lead to where those of the tool that steered them did. *)
open OUnit2
open Matchers
open Led_by_places
module Json = Yojson.Safe.Util

(* {1 A whole walk in the simulated overworld} *)

module World = Sv_overworld_sim.Sim_world
module Plane = Sv_overworld_sim.Sim_geometry

(* The player runs 5% faster than counted, and each picture's place is .2 off,
   to one side and the other in turn. A picture is asked about each .1 s, its place known .3 s
   after it was taken, one each .5 s. *)
let pace = 1.05

type walk = {
  batches : Sent.batch list;  (** the last first *)
  world : World.t;
  track : (float * Sv_motion.Goal_walk.pose) list;  (** the last first *)
}

let sent batches = List.fold_left Sent.add Sent.none (List.rev batches)
let step_ms = 100.
let frame_ms = 10.

let pose_in (world : World.t) : Sv_motion.Goal_walk.pose =
  let { World.x; y } = world.player in
  { x; y; heading = world.camera.heading }

(* A move is held for whole frames, and what is left of it for one more. *)
let rec hold world (move : Args.stick_move) ~ms =
  if ms > 0. then (
    World.step world ~left:(move.x, move.y) ~right:move.right_stick
      ~dt_ms:(Float.min ms frame_ms);
    hold world move ~ms:(ms -. frame_ms))

let run_on walk t_ms =
  let moves =
    Sent.between (sent walk.batches) ~from_ms:t_ms ~to_ms:(t_ms +. step_ms)
  in
  let one (move : Args.stick_move) =
    hold walk.world move ~ms:(float_of_int move.hold_ms)
  in
  List.iter one moves;
  { walk with track = (t_ms +. step_ms, pose_in walk.world) :: walk.track }

let read_picture t walk n t_ms =
  match List.assoc_opt (t_ms -. 300.) walk.track with
  | Some shown when n mod 5 = 0 ->
      let aside = if n mod 10 = 0 then 0.2 else -0.2 in
      t.shown :=
        Some
          {
            taken_ms = t_ms -. 300.;
            read_ms = t_ms;
            place = { shown with x = shown.x +. aside };
          }
  | _ -> ()

(* A battle of 10 s, then a second straight ahead from 1.5 beside where a flee
   is counted to set the player down, 3.3 back and 1.2 to the right. *)
let battle_ms = 10_000.

let fought walk ~from_ms =
  let until_ms = from_ms +. battle_ms in
  let world = walk.world in
  let heading = world.camera.heading in
  let back = Plane.scale (-2.3) (Plane.dir heading)
  and right = Plane.scale 2.4 (Plane.dir (Plane.right_of heading)) in
  world.player <- Plane.(add world.player (add back right));
  let ahead = batch ~from_ms:until_ms [ ahead 1_000 ] in
  let batches = ahead :: batch ~from_ms [] :: walk.batches in
  { walk with batches; track = [] }

(* The whole walk, and why it ended. *)
let walked ?battle_at route =
  let t = lead route in
  let world = World.make ~speed:pace [] in
  world.player <- { x = route.from.x; y = route.from.y };
  world.camera <- { world.camera with heading = route.from.heading };
  let battle_steps = int_of_float (battle_ms /. step_ms) in
  let rec go walk n =
    let t_ms = step_ms *. float_of_int n in
    if Some n = battle_at then go (fought walk ~from_ms:t_ms) (n + battle_steps)
    else look walk n t_ms
  and look walk n t_ms =
    let flees = Option.map (( + ) battle_steps) battle_at = Some n in
    let event = if flees then Source.Fled t_ms else picture t_ms in
    read_picture t walk n t_ms;
    match path_on ~batches:(List.rev walk.batches) t event with
    | Give_up why -> (walk, why)
    | Run run ->
        let { moves; worked_out } = laid t run in
        let next = batch ~from_ms:worked_out.start_ms moves in
        go (run_on { walk with batches = next :: walk.batches } t_ms) (n + 1)
    | Nothing_new | Unknown _ -> go (run_on walk t_ms) (n + 1)
  in
  go { batches = [ batch (opening route) ]; world; track = [] } 0

let passes track (at : Route.point) =
  let off ((_, p) : _ * Sv_motion.Goal_walk.pose) =
    Route.distance { x = p.x; y = p.y } at
  in
  List.fold_left (fun least p -> Float.min least (off p)) infinity track

(* A turn at the start, a bend, and a stretch of half a minute to the end. *)
let with_bends =
  through
    [
      place 4. 2.;
      place 15. 1.;
      place 25. 3.;
      place 38. 14.;
      place 43. 25.;
      place 29. 50.;
    ]
    route

let ends (walk, why) =
  assert_that why (contains_substring "no scene came");
  walk

let test_a_whole_walk _ =
  let walk = ends (walked with_bends) in
  assert_that
    (List.map (passes walk.track) (Route.places with_bends))
    (each (lt (module Float_ord) 0.8))

(* At 20 s, about (20, 2). *)
let test_a_walk_with_a_battle _ =
  let walk = ends (walked ~battle_at:200 with_bends) in
  assert_that
    (List.map (passes walk.track)
       (List.filter
          (fun (p : Route.point) -> p.x > 20.)
          (Route.places with_bends)))
    (each (lt (module Float_ord) 0.8))

(* A rock two seconds of running wide, right on the leg from (25, 3) to
   (38, 14). *)
let test_a_walk_round_a_rock _ =
  let points = [ place 31. 7.; place 33. 7.; place 33. 9.; place 31. 9. ] in
  let hazards : Route.hazard list = [ { id = "rock"; kind = Rock; points } ] in
  let walk = ends (walked { with_bends with hazards }) in
  let rock = Sv_ways.Ground_room.known hazards in
  let room (_, (p : Sv_motion.Goal_walk.pose)) =
    Sv_ways.Ground_room.at rock { x = p.x; y = p.y }
  in
  assert_that (List.map room walk.track) (each (gt (module Float_ord) 0.1));
  assert_that (passes walk.track (place 29. 50.)) (lt (module Float_ord) 0.8)

(* {1 The console's walks} *)

type recorded_way = {
  read_ms : float;
  start_ms : float;
  moves : Args.stick_move list;
}

let number = Json.to_number
let ms json = float_of_int (Json.to_int json)

let pose_of = function
  | [ x; y; heading ] -> pose (number x) (number y) (number heading)
  | _ -> assert_failure "a pose is right, ahead, degrees right"

let point_of json =
  match Json.to_list json with
  | [ x; y ] -> place (number x) (number y)
  | _ -> assert_failure "a place is right, ahead"

let move_of json : Args.stick_move =
  match Json.to_list json with
  | [ x; y; right; up; hold_ms ] ->
      let right_stick = (number right, number up) in
      {
        (ahead ~camera:right_stick (Json.to_int hold_ms)) with
        x = number x;
        y = number y;
      }
  | _ -> assert_failure "a move is x, y, right stick x, y, ms"

let push_of json =
  match Json.to_list json with
  | [ x; hold_ms ] -> ahead ~camera:(number x, 0.) (Json.to_int hold_ms)
  | _ -> assert_failure "a push is x, ms"

let picture_of json : Sv_place.Place_belief.picture =
  match Json.to_list json with
  | taken :: read :: place ->
      { taken_ms = ms taken; read_ms = ms read; place = pose_of place }
  | _ -> assert_failure "a picture is taken, read, place"

let list_of field of_json json =
  List.map of_json (Json.to_list (Json.member field json))

let recorded_way_of json =
  {
    read_ms = ms (Json.member "read" json);
    start_ms = ms (Json.member "start" json);
    moves = list_of "pushes" push_of json;
  }

let sent_batch json =
  batch ~from_ms:(ms (Json.member "from" json)) (list_of "moves" move_of json)

(* The ways laid at the walk's pictures. *)
let ways walk =
  let batches = list_of "sticks" sent_batch walk in
  let t =
    lead
      (through
         (list_of "places" point_of walk)
         {
           route with
           from = pose_of (Json.to_list (Json.member "from" walk));
           unplaced_ms = 60_000.;
         })
  in
  let at (picture : Sv_place.Place_belief.picture) =
    let begun =
      List.filter (fun (b : Sent.batch) -> b.from_ms <= picture.read_ms)
    in
    t.shown := Some picture;
    match ask ~batches:(begun batches) t picture.read_ms with
    | Run run ->
        let { moves; worked_out = { start_ms; _ } } = laid t run in
        Some { read_ms = picture.read_ms; start_ms; moves }
    | Nothing_new | Unknown _ | Give_up _ -> None
  in
  List.filter_map at (list_of "pictures" picture_of walk)

(* Where the player is after these moves from (0, 0), all run for as long. *)
let leads_to moves =
  Sv_motion.Motion.(pose_after on_foot)
    ~before:(0., 1.) (pose 0. 0. 0.)
    (Sv_motion.Stick_moves.first ~hold_ms:1_200 moves)

let at_the_same_pictures wanted =
  elements_are
    (List.map
       (fun w ->
         all_of
           [
             field (fun l -> l.read_ms) (float_equal w.read_ms);
             field (fun l -> l.start_ms) (float_equal ~epsilon:30. w.start_ms);
           ])
       wanted)

let leads_elsewhere wanted way =
  let there = leads_to wanted.moves and here = leads_to way.moves in
  Float.hypot (here.x -. there.x) (here.y -. there.y) > 0.2
  || Float.abs (Route.wrap (here.heading -. there.heading)) > 4.

let leads_where_the_tool_did walk _ =
  let wanted = list_of "laid" recorded_way_of walk and laid = ways walk in
  assert_that laid (at_the_same_pictures wanted);
  assert_that
    (List.combine wanted laid
    |> List.filter (fun (wanted, way) -> leads_elsewhere wanted way)
    |> List.map (fun (wanted, _) -> wanted.read_ms))
    is_empty

let recorded =
  Yojson.Safe.from_file "walk_places.json"
  |> list_of "walks" (fun walk ->
         let console_try = Json.to_int (Json.member "console_try" walk) in
         Printf.sprintf "try %d" console_try >:: leads_where_the_tool_did walk)

let () =
  run_test_tt_main
    ("place way walks"
    >::: [
           "a whole walk" >:: test_a_whole_walk;
           "one with a battle" >:: test_a_walk_with_a_battle;
           "one round a rock" >:: test_a_walk_round_a_rock;
         ]
         @ recorded)
