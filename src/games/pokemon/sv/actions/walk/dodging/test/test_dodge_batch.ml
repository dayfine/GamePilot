(* Sv_dodging.Dodge_batch, and the way of its walk (Asked_way): a batch of sticks
   while it is played. *)
open OUnit2
open Matchers
open Made_up_walk
open Known_after_a_run
open Made_up_state
module Batch = Sv_dodging.Dodge_batch
module Asked = Sv_dodging.Asked_way
module Next_way = Sv_dodging.Next_way
module Source = Sv_dodging.Way_source
module Stretch = Sv_dodging.Stretch_progress
module Path_sticks = Sv_ways.Path_sticks

let near v = float_equal ~epsilon:0.02 v
let is want = equal_to ~printer:string_of_bool want
let count want = equal_to ~printer:string_of_int want

(* It asks for 15 degrees to the right. *)
let sees_one = { unread with things = Some one_ahead }
let picture t_ms : Effects.measurements = { seq = 0; t_ms; probes = [] }

let on_frame ?(room = unknown) ?(seen = unread) ?(estimate = running)
    (batch : Batch.t) t_ms =
  Batch.on_frame ~room estimate batch (picture t_ms) seen

let start ?(estimate = standing) ?(hold_ms = 10_000) ?(moves = moves)
    ?(began_ms = 0.) walk =
  Batch.start estimate walk ~hold_ms moves ~began_ms

let started ?hold_ms ?moves ?began_ms walk =
  snd (start ?hold_ms ?moves ?began_ms walk)

(* A walk that knows nothing yet, its line this long. *)
let from_the_start ?(length = 20.) ?moves () =
  Line.start ~length
  |> Known.start Sv_motion.Loop_delays.on_console ~ground:[] ~at_ms:0.
  |> walking ?moves

(* {1 It starts} *)

(* From 3.1 s on the player runs turned by the 30 degrees. *)
let last_of_the_moves_go_out _ =
  let right = { (ahead 3_000) with x = 1.; y = 0. } in
  let moves = [ ahead 7_000; right ] in
  let walk = held 30. (walking ~moves seen_nothing) in
  let walk = { walk with turn = Batch_turn.wants walk.turn 45. } in
  let estimate, t =
    start ~estimate:running ~hold_ms:4_000 ~moves ~began_ms:3_000. walk
  in
  let sent = [ ahead 1_000; right ] in
  assert_that (t.batch.sent = sent) (is true);
  assert_that (t.batch.moves = moves) (is true);
  assert_that t.batch.hold_ms (count 4_000);
  assert_that t.batch.began_ms (near 3_000.);
  assert_that t.walk.turn.want (near 30.);
  assert_that t.walk.stretch.played_ms (count 6_000);
  assert_that t.walk.known.at_ms (near 3_000.);
  assert_that (Line.held t.walk.known.walk) (near 30.);
  assert_that (Option.is_none t.hand_over) (is true);
  assert_that t.turn_due (is false);
  assert_that t.last_frame_ms (near 0.);
  let before = Estimate.at estimate ~t_ms:3_200.
  and later = Estimate.at estimate ~t_ms:3_900. in
  assert_that (later.x -. before.x) (near 0.35)

(* The first of the moves sent goes to the right. *)
let its_line_goes_by_the_first_stick_sent _ =
  let moves = [ ahead 7_000; { (ahead 3_000) with x = 1.; y = 0. } ] in
  let walk = walking ~moves seen_nothing in
  let estimate, t =
    start ~estimate:running ~hold_ms:3_000 ~moves ~began_ms:3_000. walk
  in
  let at_the_start = Estimate.at running ~t_ms:3_000. in
  let line = Line.now_at walk.known.walk at_the_start ~stick:(1., 0.) ~deg:0. in
  assert_that (t.walk.known.walk = line) (is true);
  let later = Estimate.at estimate ~t_ms:3_900. in
  assert_that (later.x -. at_the_start.x > 0.5) (is true)

(* What it held as it began is kept for the frames. *)
let as_it_began _ =
  let known = after_two_seconds ~side:(-0.2) () in
  let ground =
    Sv_dodging.Dodge_ground.seen Sv_dodging.Dodge_ground.start
      (Made_up_ground.reading 0.1 0.2 0.9)
  in
  let t = started ~began_ms:2_500. { (walking known) with ground } in
  assert_that (Planned.dodging t.batch.plan_before) (is true);
  assert_that (t.batch.plan_before = t.walk.known.plan) (is true);
  assert_that (t.batch.ground_before = ground) (is true)

(* {1 What is left} *)

let what_is_left_by_its_clock _ =
  let left = Batch.left_at (started ~began_ms:1_000. (from_the_start ())) in
  assert_that (left 1_000.) (count 10_000);
  assert_that (left 3_500.) (count 7_500);
  assert_that (left 900.) (count 10_000);
  assert_that (left 11_500.) (count 0)

let less_far_along_when_turned _ =
  let turned = held 40. (from_the_start ()) in
  assert_that (Batch.left_at (started turned) 1_000.) (count 9_234);
  let stretch = Stretch.into_tail turned.stretch ~ms:2_000 in
  let tail = started ~hold_ms:2_000 { turned with stretch } in
  assert_that (Batch.left_at tail 1_000.) (count 1_000)

(* {1 A frame} *)

let tilt_text : Path_sticks.camera_wish -> string = function
  | As_it_is -> "as it is"
  | Tilt { by; from } -> Printf.sprintf "tilt by %g from %g" by from

let hand_over_text : Batch.hand_over -> string = function
  | Into_tail ms -> Printf.sprintf "into a tail of %d ms" ms
  | Onto_way { worked_out = { start_ms; _ }; _ } ->
      Printf.sprintf "onto a way from %g ms" start_ms
  | Camera wish -> tilt_text wish
  | Lost why -> "lost: " ^ why
  | At_the_end -> "at the end"

let handed_over =
  equal_to ~printer:(Option.fold ~none:"no hand-over" ~some:hand_over_text)

let hands_over want (looked : Batch.looked) =
  assert_that looked.now.hand_over (handed_over want)

let runs_on_with_nothing_to_do _ =
  let after = on_frame (started (from_the_start ())) 2_400. in
  hands_over None after;
  assert_that after.ends (is false);
  assert_that after.now.turn_due (is false);
  assert_that after.now.last_frame_ms (near 2_400.);
  assert_that after.now.walk.known.at_ms (near 2_400.)

let ends_for_a_turn _ =
  let after = on_frame ~seen:sees_one (started (from_the_start ())) 2_400. in
  hands_over None after;
  assert_that after.ends (is true);
  assert_that after.now.turn_due (is true);
  assert_that after.now.walk.turn.want (near 15.)

let not_for_a_frame_from_before_its_sticks _ =
  let batch = started ~began_ms:2_401. (from_the_start ()) in
  let after = on_frame ~seen:sees_one batch 2_400. in
  assert_that after.now.walk.turn.want (near 0.);
  assert_that after.ends (is false)

let turned_no_farther_than_its_room _ =
  let batch = started (from_the_start ()) in
  let after = on_frame ~room:(room 0.1 0.1) ~seen:sees_one batch 2_400. in
  assert_that after.now.walk.turn.want (near 0.);
  assert_that after.ends (is false)

let not_toward_an_edge_beside_its_way _ =
  let wants left right =
    let source =
      Made_up_source.source ~beside:{ left; right }
        ~camera:Source.camera_left_alone (fun _ -> Nothing_new)
    in
    let walk = { (from_the_start ()) with way = Some (Next_way.make source) } in
    (on_frame ~seen:sees_one (started walk) 2_400.).now.walk.turn.want
  in
  assert_that (wants None None) (near 15.);
  assert_that (wants (Some Drop) None) (near 15.);
  assert_that (wants None (Some Drop)) (lt (module Float_ord) 0.);
  assert_that (wants (Some River) (Some Drop)) (near 0.)

let never_turned_as_it_stands _ =
  let walk = from_the_start ~moves:[ Sv_motion.Stick_moves.still 5_000 ] () in
  let after = on_frame ~seen:sees_one (started walk) 2_400. in
  assert_that after.now.turn_due (is true);
  assert_that after.ends (is false)

(* {1 The end of its line} *)

(* Off its way since a turn: after 2.4 s it is 1 s short of the end point. *)
let detoured ?(hold_ms = 2_500) () =
  let walk = from_the_start ~length:3.3 () in
  let turn = Batch_turn.turned (Batch_turn.wants walk.turn 5.) ~at_ms:0. in
  started ~hold_ms { walk with turn = Batch_turn.by turn ~deg:0. }

let on_to_its_lines_end _ =
  let after = on_frame (detoured ()) 2_400. in
  hands_over (Some (Into_tail 1_000)) after;
  assert_that after.ends (is true);
  let before = on_frame (detoured ~hold_ms:2_600 ()) 2_400. in
  hands_over None before;
  assert_that before.ends (is false)

(* {1 Its way} *)

let wish = Path_sticks.Tilt { by = 3.; from = 36. }

(* It answers every event with this, and wishes this of the camera, once. *)
let asks_with wish_at answer walk : Walk.state =
  let camera = Made_up_source.wishes_once wish_at in
  let source = Made_up_source.source ~camera (fun _ -> answer) in
  { walk with way = Some (Next_way.make source) }

let asks ?(camera = Path_sticks.As_it_is) =
  asks_with (fun _ ~t_ms:_ ~start_ms:_ -> camera)

let run_from start_ms : Source.run =
  {
    stretch = Moves [ ahead 4_000 ];
    worked_out = { asked_ms = 2_000.; start_ms };
  }

let run = run_from 2_300.

(* Long after the frames here. *)
let later = run_from 9_000.

let its_way_goes_first _ =
  let detoured = detoured () in
  let with_way answer =
    let walk = asks ~camera:wish answer detoured.walk in
    on_frame ~seen:sees_one (Batch.with_walk detoured walk) 2_400.
  in
  let onto = with_way (Run run) in
  hands_over (Some (Onto_way run)) onto;
  let news = fst (Asked.news onto.now.walk) in
  let taken = Next_way.Taken { at_ms = 2_400.; worked_out = run.worked_out } in
  assert_that news (elements_are [ equal_to ~printer:Next_way.text taken ]);
  assert_that onto.ends (is true);
  assert_that onto.now.turn_due (is true);
  assert_that (Batch.runs_on onto.now) (is true);
  let lost = with_way (Give_up "dark") in
  hands_over (Some (Lost "dark")) lost;
  assert_that lost.ends (is true);
  assert_that (Batch.runs_on lost.now) (is false);
  let at_the_end = with_way At_the_end in
  hands_over (Some At_the_end) at_the_end;
  assert_that at_the_end.ends (is true);
  assert_that (Batch.runs_on at_the_end.now) (is false);
  hands_over (Some (Into_tail 1_000)) (with_way Nothing_new)

let the_first_asked_for_stays _ =
  let detoured = detoured () in
  let first =
    on_frame (Batch.with_walk detoured (asks (Run run) detoured.walk)) 2_400.
  in
  let now_lost = asks (Give_up "dark") first.now.walk in
  let later =
    on_frame ~seen:sees_one (Batch.with_walk first.now now_lost) 2_500.
  in
  hands_over (Some (Onto_way run)) later;
  assert_that later.ends (is true);
  assert_that later.now.turn_due (is false);
  assert_that later.now.last_frame_ms (near 2_500.)

(* Its way sets the player down 5 to the right, and answers this. *)
let puts_it_right ?(camera = Source.camera_left_alone) answer walk : Walk.state
    =
  let told estimate =
    Estimate.set_down estimate ~error:0. ~t_ms:2_400.
      { x = 5.; y = 2.; heading = 0. }
  in
  let source = Made_up_source.source ~camera (fun _ -> answer) in
  let on estimate event =
    { (source.on estimate event) with estimate = told estimate }
  in
  { walk with way = Some (Next_way.make { source with on }) }

let what_its_way_says_is_kept _ =
  let walk = puts_it_right (Unknown "dark") (from_the_start ()) in
  let after = on_frame (started walk) 2_400. in
  assert_that (Estimate.at after.estimate ~t_ms:2_400.).x (near 5.);
  let news = fst (Asked.news after.now.walk) in
  assert_that news
    (elements_are [ equal_to ~printer:Next_way.text (Not_known "dark") ])

let runs_on_unless_lost _ =
  let runs_on hand_over looked =
    hands_over hand_over looked;
    assert_that (Batch.runs_on looked.now) (is true)
  in
  runs_on None (on_frame (started (from_the_start ())) 2_400.);
  runs_on (Some (Into_tail 1_000)) (on_frame (detoured ()) 2_400.);
  let walk = asks ~camera:wish Nothing_new (from_the_start ()) in
  runs_on (Some (Camera wish)) (on_frame (started walk) 2_400.)

(* {1 Its camera} *)

let camera_at ?(hold_ms = 10_000) ?(began_ms = 0.) ?(change = Fun.id) t_ms =
  let walk = change (asks ~camera:wish Nothing_new (from_the_start ())) in
  (on_frame (started ~hold_ms ~began_ms walk) t_ms).now.hand_over

let moved = Some (Batch.Camera wish)

(* The walk goes on with a source that has had its wish. *)
let its_camera_wishes_once _ =
  let walk = asks ~camera:wish Nothing_new (from_the_start ()) in
  let after = on_frame (started walk) 2_400. in
  hands_over moved after;
  let next =
    Asked.camera running after.now.walk ~t_ms:2_400. ~start_ms:2_560.
  in
  assert_that (fst next) (equal_to ~printer:tilt_text As_it_is)

(* A camera that wishes by where it is told the player is. *)
let its_camera_hears_the_place_its_way_gave _ =
  let camera =
    Made_up_source.wishes_once (fun estimate ~t_ms ~start_ms:_ ->
        let by = Float.round (Estimate.at estimate ~t_ms).x in
        Tilt { by; from = 36. })
  in
  let walk = puts_it_right ~camera Nothing_new (from_the_start ()) in
  hands_over
    (Some (Camera (Tilt { by = 5.; from = 36. })))
    (on_frame (started walk) 2_400.)

let the_camera_moved_as_it_runs _ =
  assert_that (camera_at 2_400.) (handed_over moved);
  assert_that (camera_at ~began_ms:2_051. 2_400.) (handed_over None);
  assert_that (camera_at ~began_ms:2_050. 2_400.) (handed_over moved);
  assert_that (camera_at ~hold_ms:3_160 2_400.) (handed_over moved);
  assert_that (camera_at ~hold_ms:3_159 2_400.) (handed_over None)

(* A camera that wishes by the times it is told. *)
let tells_its_times =
  asks_with
    (fun _ ~t_ms ~start_ms -> Path_sticks.Tilt { by = start_ms; from = t_ms })
    Source.Nothing_new

let by_when_new_sticks_would_start _ =
  let walk = tells_its_times (from_the_start ()) in
  let after = on_frame (started walk) 2_400. in
  hands_over (Some (Camera (Tilt { by = 2_560.; from = 2_400. }))) after;
  let wished =
    Asked.camera_meanwhile running walk ~t_ms:2_400. ~start_ms:2_700.
  in
  assert_that (fst wished = Tilt { by = 2_700.; from = 2_400. }) (is true)

let left_alone_while_a_way_waits _ =
  let walk = asks ~camera:wish (Run later) (from_the_start ()) in
  hands_over None (on_frame (started walk) 2_400.)

let not_past_the_end_nor_standing _ =
  let in_tail (walk : Walk.state) =
    { walk with stretch = Stretch.into_tail walk.stretch ~ms:4_000 }
  and stands (walk : Walk.state) =
    { walk with stretch = Stretch.onto_stands walk.stretch }
  in
  assert_that
    (camera_at ~hold_ms:4_000 ~change:in_tail 2_400.)
    (handed_over None);
  assert_that (camera_at ~change:stands 2_400.) (handed_over None)

(* {1 The way in its state} *)

let given_whole_it_hears_nothing _ =
  let walk = from_the_start () in
  let heard = Asked.on running walk (Picture (picture 2_400.)) in
  assert_that (heard.due = Run_on) (is true);
  assert_that (heard.walk == walk) (is true);
  assert_that (heard.estimate == running) (is true);
  let wished ask = fst (ask running walk ~t_ms:2_400. ~start_ms:2_560.) in
  assert_that (wished Asked.camera = As_it_is) (is true);
  assert_that (wished Asked.camera_meanwhile = As_it_is) (is true);
  assert_that (Asked.course running walk ~t_ms:2_400.) is_none;
  assert_that (fst (Asked.news walk) = []) (is true)

(* A way that waits for its start leaves the camera alone meanwhile. *)
let its_state_goes_on_with_it _ =
  let walk = asks ~camera:wish (Run later) (from_the_start ()) in
  let on (walk : Walk.state) t_ms =
    Asked.on running walk (Picture (picture t_ms))
  in
  let heard = on walk 2_400. in
  assert_that (heard.due = Run_on) (is true);
  let wished ask walk = fst (ask running walk ~t_ms:2_400. ~start_ms:2_560.) in
  assert_that (wished Asked.camera_meanwhile walk = wish) (is true);
  assert_that (wished Asked.camera_meanwhile heard.walk = As_it_is) (is true);
  assert_that (wished Asked.camera heard.walk = wish) (is true);
  let lost = asks (Unknown "dark") (from_the_start ()) in
  let news, told = Asked.news (on lost 2_400.).walk in
  assert_that (news = [ Next_way.Not_known "dark" ]) (is true);
  assert_that (fst (Asked.news told) = []) (is true)

let the_heading_it_is_told _ =
  let source =
    Made_up_source.source ~camera:Source.camera_left_alone (fun _ ->
        Nothing_new)
  in
  let source = { source with course = (fun _ ~t_ms -> Some (t_ms /. 100.)) } in
  let walk = { (from_the_start ()) with way = Some (Next_way.make source) } in
  assert_that (Asked.course running walk ~t_ms:2_400.) (is_some_and (near 24.))

let suite =
  "dodge batch"
  >::: [
         "last of the moves go out" >:: last_of_the_moves_go_out;
         "its line goes by the first stick sent"
         >:: its_line_goes_by_the_first_stick_sent;
         "as it began" >:: as_it_began;
         "what is left by its clock" >:: what_is_left_by_its_clock;
         "less far along when turned" >:: less_far_along_when_turned;
         "runs on with nothing to do" >:: runs_on_with_nothing_to_do;
         "ends for a turn" >:: ends_for_a_turn;
         "not for a frame from before its sticks"
         >:: not_for_a_frame_from_before_its_sticks;
         "turned no farther than its room" >:: turned_no_farther_than_its_room;
         "not toward an edge beside its way"
         >:: not_toward_an_edge_beside_its_way;
         "never turned as it stands" >:: never_turned_as_it_stands;
         "on to its line's end" >:: on_to_its_lines_end;
         "its way goes first" >:: its_way_goes_first;
         "the first asked for stays" >:: the_first_asked_for_stays;
         "what its way says is kept" >:: what_its_way_says_is_kept;
         "runs on unless lost" >:: runs_on_unless_lost;
         "the camera moved as it runs" >:: the_camera_moved_as_it_runs;
         "its camera wishes once" >:: its_camera_wishes_once;
         "its camera hears the place its way gave"
         >:: its_camera_hears_the_place_its_way_gave;
         "by when new sticks would start" >:: by_when_new_sticks_would_start;
         "left alone while a way waits" >:: left_alone_while_a_way_waits;
         "not past the end nor standing" >:: not_past_the_end_nor_standing;
         "given whole it hears nothing" >:: given_whole_it_hears_nothing;
         "its state goes on with it" >:: its_state_goes_on_with_it;
         "the heading it is told" >:: the_heading_it_is_told;
       ]

let () = run_test_tt_main suite
