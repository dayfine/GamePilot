(* The way laid from places read on a map (Sv_walk.Place_way): made-up walks for
   each rule, then the pictures and sticks of two console walks
   (walk_places.json), where the ways must lead to where those of the Python
   tool that steers them do. *)
open OUnit2
open Matchers
module Way = Sv_walk.Place_way
module Source = Sv_walk.Way_source
module Sent = Sv_walk.Sent_sticks
module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route
module Json = Yojson.Safe.Util

let pose x y heading : Sv_nav.Goal_walk.pose = { x; y; heading }
let place x y : Route.point = { x; y }

let move ?(right_stick = (0., 0.)) hold_ms : Args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let batch ?(from_ms = 0.) moves : Sent.batch =
  { asked_ms = from_ms; from_ms; moves; turned = false }

(* {1 Made-up walks: 30 s straight ahead from (0, 0)} *)

let route : Way.route =
  {
    from = pose 0. 0. 0.;
    places = [ place 0. 30. ];
    ground = Sv_nav.Ground_room.open_ground;
    unplaced_ms = 6_000.;
  }

let running = [ batch [ move 30_000 ] ]

let asked ?(batches = running) ?(battles = 0) ?(in_battle = false) ?stands_since
    t_ms : Source.asked =
  let sent = List.fold_left Sent.add Sent.none batches in
  { t_ms; sent; battles; in_battle; stands_since }

(* A picture 0.3 s old shows the player at (x, y). *)
let read t ~at_ms x y =
  Way.place_read t
    { taken_ms = at_ms -. 300.; read_ms = at_ms; place = pose x y 0. }

let way =
  matching ~msg:"no way" (function
    | Source.Run way -> Some way
    | Nothing_new | Unknown _ | Give_up _ -> None)

let nothing_new answer = assert_that answer (equal_to Source.Nothing_new)

let unknown =
  matching ~msg:"not unknown" (function
    | Source.Unknown why -> Some why
    | Run _ | Nothing_new | Give_up _ -> None)

let gives_up =
  matching ~msg:"goes on" (function
    | Source.Give_up why -> Some why
    | Run _ | Nothing_new | Unknown _ -> None)

let length_ms (way : Source.way) =
  List.fold_left (fun ms m -> ms + m.Args.hold_ms) 0 way.moves

let int = equal_to ~printer:string_of_int

let test_a_way_from_a_place _ =
  let t = Way.make route in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (Way.source t (asked 5_000.))
    (way
       (all_of
          [
            field
              (fun w -> w.Source.worked_out)
              (equal_to
                 ({ asked_ms = 4_700.; start_ms = 5_350. }
                   : Sv_walk.Stretch_start.worked_out));
            field length_ms (int 3_350);
          ]))

(* Its picture is turned to the place left, 5 degrees to the right. *)
let test_it_turns_to_the_next_place _ =
  let t = Way.make { route with places = [ place 5. 30. ] } in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (Way.source t (asked 5_000.))
    (way
       (field
          (fun w -> (List.hd w.Source.moves).right_stick)
          (equal_to (0.35, 0.))))

let test_a_way_is_begun_before_the_next _ =
  let t = Way.make route in
  let at t_ms y =
    read t ~at_ms:t_ms 0. y;
    Way.source t (asked t_ms)
  in
  assert_that (at 5_000. 4.6) (way __);
  assert_that (at 5_400. 5.) nothing_new;
  assert_that (at 5_700. 5.3) (way __);
  assert_that (Way.source t (asked 6_100.)) nothing_new

let test_a_place_far_off_the_count_is_not_known _ =
  let t = Way.make route in
  read t ~at_ms:5_000. 4. 4.6;
  assert_that (Way.source t (asked 5_000.)) (unknown __)

let test_it_starts_when_the_camera_is_still _ =
  let t = Way.make route in
  let pushed =
    [ batch [ move 5_000; move ~right_stick:(0.35, 0.) 600; move 9_000 ] ]
  in
  read t ~at_ms:5_000. 0. 4.6;
  assert_that
    (Way.source t (asked ~batches:pushed 5_000.))
    (way
       (field
          (fun w -> w.Source.worked_out.start_ms)
          (float_equal ~epsilon:1. 5_600.)))

(* It ran 4 s to a rock and pushes against it for 2 s more. *)
let test_a_player_at_a_rock_is_not_counted_on _ =
  let t = Way.make route in
  let look ?stands_since t_ms =
    ignore (Way.source t (asked ?stands_since t_ms))
  in
  let ahead_at t_ms = (Way.player t ~t_ms).y in
  let about = float_equal ~epsilon:0.15 in
  List.iter look [ 1_000.; 2_000.; 3_000.; 4_000.; 4_900. ];
  look ~stands_since:4_000. 5_000.;
  assert_that (ahead_at 5_000.) (about 4.);
  look ~stands_since:4_000. 6_000.;
  assert_that (ahead_at 6_000.) (about 4.);
  look 7_000.;
  assert_that (ahead_at 7_000.) (about 5.)

(* {1 Without a place} *)

let test_it_leads_on_before_the_sticks_run_out _ =
  let t = Way.make route in
  let short = [ batch [ move 4_000 ] ] in
  assert_that (Way.source t (asked ~batches:short 2_500.)) nothing_new;
  assert_that
    (Way.source t (asked ~batches:short 3_100.))
    (way (field length_ms (int 2_000)))

let test_it_gives_up_after_the_limit _ =
  let t = Way.make route in
  assert_that (Way.source t (asked 5_900.)) nothing_new;
  assert_that (Way.source t (asked 6_100.)) (gives_up __)

(* {1 The two ends} *)

let ends_at = field (Sv_nav.Stick_motion.after ~before:(0., 1.) (pose 0. 0. 0.))

let near_place x y =
  all_of
    [
      field (fun p -> p.Sv_nav.Goal_walk.x) (float_equal ~epsilon:0.3 x);
      field (fun p -> p.Sv_nav.Goal_walk.y) (float_equal ~epsilon:0.3 y);
    ]

(* For 3 s, turning from a stand. *)
let test_it_sets_off_through_the_first_places _ =
  let corner = { route with places = [ place 1. 1.; place 2. 2. ] } in
  let far = { route with places = [ place 0. 20. ] } in
  assert_that (Way.opening corner) (ends_at (near_place 2. 2.));
  assert_that (Way.opening far) (ends_at (near_place 0. 3.))

(* A corner at (0, 4), then right to (4, 4): from 1 before that on, straight on
   to the right for 2.5 s. *)
let at_the_end t t_ms =
  let sent =
    [ batch [ move 3_500; move ~right_stick:(0.35, 0.) 2_900; move 30_000 ] ]
  in
  Way.source t (asked ~batches:sent t_ms)

let corner () =
  Way.make { route with places = [ place 0. 0.; place 0. 4.; place 4. 4. ] }

let test_past_the_last_place_it_runs_on_a_moment _ =
  let t = corner () in
  assert_that (at_the_end t 5_000.) nothing_new;
  assert_that (at_the_end t 7_500.) (way (field length_ms (int 2_500)));
  assert_that (at_the_end t 10_300.) nothing_new;
  assert_that (at_the_end t 10_400.) (gives_up __)

(* {1 After a flee} *)

(* The stick is let go at 5 s, about (0, 4.7), for a battle of 10 s, and runs on
   from there at once. *)
let before_the_battle = [ batch [ move 5_000; move 9_000 ] ]

let after_the_battle =
  [ batch ~from_ms:5_000. []; batch ~from_ms:15_000. [ move 9_000 ] ]

let into_a_battle route =
  let t = Way.make route in
  assert_that
    (Way.source t (asked ~batches:before_the_battle 4_950.))
    nothing_new;
  t

let back t t_ms = Way.source t (asked ~batches:after_the_battle ~battles:1 t_ms)

(* The next place is a little to the left of the landing, about (1.2, 1.4). *)
let test_a_way_at_once_from_the_landing _ =
  let t =
    into_a_battle { route with places = [ place 0. 5.5; place 0. 30. ] }
  in
  read t ~at_ms:15_000. 0. 4.6;
  assert_that (back t 15_100.)
    (way
       (all_of
          [
            field (fun w -> w.Source.worked_out.start_ms) (float_equal 15_450.);
            field
              (fun w -> (List.hd w.Source.moves).right_stick)
              (equal_to (-0.35, 0.));
            field length_ms (int 6_000);
          ]))

(* A rock right of the way on, so that there are ways to try. *)
let past_a_rock =
  let points = [ place 2. 6.; place 4. 6.; place 4. 9.; place 2. 9. ] in
  let ground =
    Sv_nav.Ground_room.known [ { id = "rock"; kind = Rock; points } ]
  in
  { route with places = [ place 0. 5.5; place 0. 30. ]; ground }

(* The words allocated tell how much is worked out, whatever the machine. *)
let worked_for answer =
  let before = Gc.minor_words () in
  let answer = answer () in
  (answer, Gc.minor_words () -. before)

let test_the_way_after_a_flee_is_ready_before_it _ =
  let batches = [ batch ~from_ms:5_000. [] ] in
  let over t = Way.source t (asked ~batches ~battles:1 15_000.) in
  let unready, all_the_work =
    let t = into_a_battle past_a_rock in
    worked_for (fun () -> over t)
  in
  let t = into_a_battle past_a_rock in
  nothing_new (Way.source t (asked ~batches ~in_battle:true 10_000.));
  let ready, work = worked_for (fun () -> over t) in
  assert_that ready (equal_to unready);
  assert_that work (lt (module Float_ord) (all_the_work /. 10.))

let test_a_place_corrects_the_landing _ =
  let t = into_a_battle route in
  assert_that (back t 15_100.) (way __);
  read t ~at_ms:16_000. 1.3 1.9;
  assert_that (back t 16_000.)
    (way (field (fun w -> w.Source.worked_out.asked_ms) (float_equal 15_700.)))

(* {1 A whole walk in a made-up world} *)

(* The player runs 5% faster than counted, and every second picture's place is
   .2 off to a side. A picture is asked about each .1 s, its place known .3 s
   after it was taken, one each .5 s. *)
let pace = 1.05

type walk = {
  batches : Sent.batch list;  (** the last first *)
  at : Sv_nav.Goal_walk.pose;
  before : float * float;
  track : (float * Sv_nav.Goal_walk.pose) list;  (** the last first *)
}

let sent batches = List.fold_left Sent.add Sent.none (List.rev batches)
let step_ms = 100.

let run_on walk t_ms =
  let moves =
    Sent.between (sent walk.batches) ~from_ms:t_ms ~to_ms:(t_ms +. step_ms)
  in
  let at = Sv_nav.Stick_motion.after ~before:walk.before walk.at moves in
  let faster a b = a +. (pace *. (b -. a)) in
  let at = { at with x = faster walk.at.x at.x; y = faster walk.at.y at.y } in
  let before =
    List.fold_left (fun _ (m : Args.stick_move) -> (m.x, m.y)) walk.before moves
  in
  { walk with at; before; track = (t_ms +. step_ms, at) :: walk.track }

let read_picture t walk n t_ms =
  match List.assoc_opt (t_ms -. 300.) walk.track with
  | Some shown when n mod 5 = 0 ->
      let aside = if n mod 10 = 0 then 0.2 else -0.2 in
      Way.place_read t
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
  let angle = walk.at.heading *. Float.pi /. 180. in
  let back = 2.3 and right = 2.4 in
  let at =
    {
      walk.at with
      x = walk.at.x -. (back *. sin angle) +. (right *. cos angle);
      y = walk.at.y -. (back *. cos angle) -. (right *. sin angle);
    }
  in
  let ahead = batch ~from_ms:until_ms [ move 1_000 ] in
  let batches = ahead :: batch ~from_ms [] :: walk.batches in
  { batches; at; before = (0., 0.); track = [] }

(* The whole walk, and why it ended. *)
let walked ?battle_at route =
  let t = Way.make route in
  let battle_steps = int_of_float (battle_ms /. step_ms) in
  let rec go walk n =
    let t_ms = step_ms *. float_of_int n in
    if Some n = battle_at then go (fought walk ~from_ms:t_ms) (n + battle_steps)
    else look walk n t_ms
  and look walk n t_ms =
    let battles = match battle_at with Some at when n > at -> 1 | _ -> 0 in
    read_picture t walk n t_ms;
    let sent = sent walk.batches in
    match
      Way.source t
        { t_ms; sent; battles; in_battle = false; stands_since = None }
    with
    | Give_up why -> (walk, why)
    | Run { moves; worked_out } ->
        let next = batch ~from_ms:worked_out.start_ms moves in
        go (run_on { walk with batches = next :: walk.batches } t_ms) (n + 1)
    | Nothing_new | Unknown _ -> go (run_on walk t_ms) (n + 1)
  in
  go
    {
      batches = [ batch (Way.opening route) ];
      at = route.from;
      before = (0., 0.);
      track = [];
    }
    0

let passes track (at : Route.point) =
  let off ((_, p) : _ * Sv_nav.Goal_walk.pose) =
    Route.distance { x = p.x; y = p.y } at
  in
  List.fold_left (fun least p -> Float.min least (off p)) infinity track

(* A turn at the start, a bend, and a stretch of half a minute to the end. *)
let with_bends =
  {
    route with
    places =
      [
        place 4. 2.;
        place 15. 1.;
        place 25. 3.;
        place 38. 14.;
        place 43. 25.;
        place 29. 50.;
      ];
  }

let ends (walk, why) =
  assert_that why (contains_substring "no scene came");
  walk

let test_a_whole_walk _ =
  let walk = ends (walked with_bends) in
  assert_that
    (List.map (passes walk.track) with_bends.places)
    (each (lt (module Float_ord) 0.8))

(* At 20 s, about (20, 2). *)
let test_a_walk_with_a_battle _ =
  let walk = ends (walked ~battle_at:200 with_bends) in
  assert_that
    (List.map (passes walk.track)
       (List.filter (fun (p : Route.point) -> p.x > 20.) with_bends.places))
    (each (lt (module Float_ord) 0.8))

(* A rock two seconds of running wide, right on the leg from (25, 3) to
   (38, 14). *)
let test_a_walk_round_a_rock _ =
  let points = [ place 31. 7.; place 33. 7.; place 33. 9.; place 31. 9. ] in
  let rock =
    Sv_nav.Ground_room.known [ { id = "rock"; kind = Rock; points } ]
  in
  let walk = ends (walked { with_bends with ground = rock }) in
  let room (_, (p : Sv_nav.Goal_walk.pose)) =
    Sv_nav.Ground_room.at rock { x = p.x; y = p.y }
  in
  assert_that (List.map room walk.track) (each (gt (module Float_ord) 0.1));
  assert_that (passes walk.track (place 29. 50.)) (lt (module Float_ord) 0.8)

(* {1 The console's walks} *)

type laid = { read_ms : float; start_ms : float; moves : Args.stick_move list }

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
        (move ~right_stick (Json.to_int hold_ms)) with
        x = number x;
        y = number y;
      }
  | _ -> assert_failure "a move is x, y, right stick x, y, ms"

let push_of json =
  match Json.to_list json with
  | [ x; hold_ms ] -> move ~right_stick:(number x, 0.) (Json.to_int hold_ms)
  | _ -> assert_failure "a push is x, ms"

let picture_of json : Sv_nav.Place_belief.picture =
  match Json.to_list json with
  | taken :: read :: place ->
      { taken_ms = ms taken; read_ms = ms read; place = pose_of place }
  | _ -> assert_failure "a picture is taken, read, place"

let list_of field of_json json =
  List.map of_json (Json.to_list (Json.member field json))

let laid_of json =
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
    Way.make
      {
        from = pose_of (Json.to_list (Json.member "from" walk));
        places = list_of "places" point_of walk;
        ground = Sv_nav.Ground_room.open_ground;
        unplaced_ms = 60_000.;
      }
  in
  let at (picture : Sv_nav.Place_belief.picture) =
    let begun =
      List.filter (fun (b : Sent.batch) -> b.from_ms <= picture.read_ms)
    in
    Way.place_read t picture;
    match Way.source t (asked ~batches:(begun batches) picture.read_ms) with
    | Run { moves; worked_out = { start_ms; _ } } ->
        Some { read_ms = picture.read_ms; start_ms; moves }
    | Nothing_new | Unknown _ | Give_up _ -> None
  in
  List.filter_map at (list_of "pictures" picture_of walk)

(* Where the player is after these moves from (0, 0), all run for as long. *)
let leads_to moves =
  let rec first ms = function
    | (m : Args.stick_move) :: rest when m.hold_ms < ms ->
        m :: first (ms - m.hold_ms) rest
    | m :: _ -> [ { m with hold_ms = ms } ]
    | [] -> []
  in
  Sv_nav.Stick_motion.after ~before:(0., 1.) (pose 0. 0. 0.) (first 1_200 moves)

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

(* [elsewhere]: when the pictures were read whose ways lead another way. *)
let leads_where_python_does walk ~elsewhere _ =
  let wanted = list_of "laid" laid_of walk and laid = ways walk in
  assert_that laid (at_the_same_pictures wanted);
  assert_that
    (List.combine wanted laid
    |> List.filter (fun (wanted, way) -> leads_elsewhere wanted way)
    |> List.map (fun (wanted, _) -> wanted.read_ms))
    (elements_are (List.map float_equal elsewhere))

(* The next two places lie so near each other that a turn between them is just
   possible for the tool, whose camera turns a little slower, and not here: the
   first is left out. *)
let elsewhere = function 22 -> [ 2990. ] | _ -> []

let recorded =
  Yojson.Safe.from_file "walk_places.json"
  |> list_of "walks" (fun walk ->
         let console_try = Json.to_int (Json.member "console_try" walk) in
         Printf.sprintf "try %d" console_try
         >:: leads_where_python_does walk ~elsewhere:(elsewhere console_try))

let () =
  run_test_tt_main
    ("place way"
    >::: [
           "from a place" >:: test_a_way_from_a_place;
           "turns to the next" >:: test_it_turns_to_the_next_place;
           "one at a time" >:: test_a_way_is_begun_before_the_next;
           "a doubted place" >:: test_a_place_far_off_the_count_is_not_known;
           "a still camera" >:: test_it_starts_when_the_camera_is_still;
           "at a rock" >:: test_a_player_at_a_rock_is_not_counted_on;
           "leads on" >:: test_it_leads_on_before_the_sticks_run_out;
           "sets off" >:: test_it_sets_off_through_the_first_places;
           "the end" >:: test_past_the_last_place_it_runs_on_a_moment;
           "after a flee" >:: test_a_way_at_once_from_the_landing;
           "ready before it" >:: test_the_way_after_a_flee_is_ready_before_it;
           "a place after it" >:: test_a_place_corrects_the_landing;
           "a whole walk" >:: test_a_whole_walk;
           "one with a battle" >:: test_a_walk_with_a_battle;
           "one round a rock" >:: test_a_walk_round_a_rock;
           "gives up" >:: test_it_gives_up_after_the_limit;
         ]
         @ recorded)
