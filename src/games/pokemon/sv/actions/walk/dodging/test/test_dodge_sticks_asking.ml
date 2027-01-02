(* Sv_dodging.Dodge_sticks: a walk that asks its way, played in a made-up
   game. *)
open OUnit2
open Matchers
open Made_up_game
open Made_up_walk
module Source = Sv_dodging.Way_source
module Path_sticks = Sv_ways.Path_sticks

let is want = equal_to ~printer:string_of_bool want
let near = float_equal ~epsilon:0.06

(* It sets off on 3 s ahead, and asks this source. *)
let asks ?course ?downhill ?(camera = Source.camera_left_alone)
    ?(opening = 3_000) script answer =
  walk script
    (asking
       (Made_up_source.source ?course ?downhill ~camera answer)
       [ ahead opening ])

let silent _ = Source.Nothing_new

(* A way to the right, asked for when it is told. *)
let to_the_right ~start_ms event : Source.answer =
  let right = { (ahead 2_000) with x = 0.6; y = 0.8 } in
  let worked_out : Source.worked_out =
    { asked_ms = Source.at_ms event; start_ms }
  in
  Run { stretch = Moves [ right ]; worked_out }

let picture_at at_ms answer (event : Source.event) =
  match event with
  | Picture m when m.t_ms >= at_ms && m.t_ms < at_ms +. frame_ms -> answer event
  | Picture _ | Battle_began _ | Fled _ -> Source.Nothing_new

(* {1 Its way} *)

let takes_the_way_told _ =
  let walk = asks quiet (picture_at 1_000. (to_the_right ~start_ms:1_060.)) in
  fails walk "no_way";
  sends walk
    [
      went 160. (0.00, 1.00) 3000;
      went 1220. (0.60, 0.80) 2000;
      went 3380. (0.00, 0.00) 60000;
    ];
  assert_that walk.kept (elements_are [ is true ]);
  assert_that walk.log (size_is 1)

let no_way_for_a_minute _ =
  let walk = asks quiet silent in
  fails walk "no_way";
  sends walk [ went 160. (0.00, 1.00) 3000; went 3320. (0.00, 0.00) 60000 ]

(* Its sticks are let go. A lost way is no arrival where a scene may be missing
   either. *)
let the_source_gives_up _ =
  let gives_up scene =
    let source =
      Made_up_source.source ~camera:Source.camera_left_alone
        (picture_at 1_000. (fun _ -> Source.Give_up "no edge"))
    in
    let walk = walk quiet (asking ~scene source [ ahead 3_000 ]) in
    fails walk "way_lost" ~saying:"no edge";
    assert_that walk.ended_ms (near 1_060.);
    assert_that walk.kept (elements_are [ is false ])
  in
  List.iter gives_up [ Must_come; May_come ]

(* Its sticks are let go there too; only where a scene may be missing is that
   the walk's end. *)
let its_way_is_at_its_end _ =
  let to_the_end scene =
    let source =
      Made_up_source.source ~camera:Source.camera_left_alone
        (picture_at 1_000. (fun _ -> Source.At_the_end))
    in
    let walk = walk quiet (asking ~scene source [ ahead 3_000 ]) in
    assert_that walk.ended_ms (near 1_060.);
    assert_that walk.kept (elements_are [ is false ]);
    walk
  in
  ignore (ends_ok (to_the_end May_come) : outcome);
  fails (to_the_end Must_come) "way_lost" ~saying:"no scene came"

(* The estimate its source corrects is the walk's, at a picture and at a flee. *)
let its_source_corrects_the_estimate _ =
  let to_the_side at_ms estimate =
    Estimate.set_down estimate ~error:0. ~t_ms:at_ms
      { (Estimate.at estimate ~t_ms:at_ms) with x = 5. }
  in
  let at_the_end script corrects =
    let source =
      Made_up_source.source ~corrects ~camera:Source.camera_left_alone silent
    in
    let walk = walk script (asking source [ ahead 3_000 ]) in
    (Estimate.at walk.estimate ~t_ms:walk.ended_ms).x
  in
  let at_a_picture (event : Source.event) =
    match event with
    | Picture m when m.t_ms >= 3_000. -> to_the_side m.t_ms
    | Picture _ | Battle_began _ | Fled _ -> Fun.id
  and at_a_flee (event : Source.event) =
    match event with
    | Fled at_ms -> to_the_side at_ms
    | Picture _ | Battle_began _ -> Fun.id
  in
  assert_that (at_the_end quiet at_a_picture) (near 5.);
  assert_that (at_the_end (stops_at [ over 1_000. ]) at_a_flee) (near 5.)

(* The path's points are run through, from the place it was laid. *)
let takes_a_path_told _ =
  let path : Sv_ways.Planned_path.t =
    {
      from = { x = 0.; y = 1.; heading = 0. };
      points = [ { x = 0.; y = 3. } ];
      camera = Turns;
      ending = Last_point;
    }
  in
  let told event : Source.answer =
    Run
      {
        stretch = Path path;
        worked_out = { asked_ms = Source.at_ms event; start_ms = 1_060. };
      }
  in
  let walk = asks quiet (picture_at 1_000. told) in
  sends walk
    [
      went 160. (0.00, 1.00) 3000;
      went 1220. (0.00, 1.00) 2033;
      went 3413. (0.00, 0.00) 60000;
    ]

let its_course_is_told _ =
  let script = { quiet with gone = (fun t_ms -> t_ms > 1_000.) } in
  let walk = asks ~course:30. script silent in
  assert_that walk.courses
    (elements_are [ is_some_and (near 30.); is_some_and (near 30.) ])

(* In the races it runs in and in the one that waits for what opened. *)
let is_told_that_it_is_downhill _ =
  let script = { quiet with gone = (fun t_ms -> t_ms > 1_000.) } in
  let told downhill = (asks ?downhill script silent).downhill in
  assert_that (told (Some true)) (elements_are [ equal_to true; equal_to true ]);
  assert_that (told None) (elements_are [ equal_to false; equal_to false ])

(* {1 Its camera} *)

(* It wishes for 3 degrees down from then on, until it has them. *)
let lowers_at from_ms =
  Made_up_source.wishes_once (fun _ ~t_ms ~start_ms:_ ->
      if t_ms >= from_ms then Tilt { by = 3.; from = 36. } else As_it_is)

let downs outcome = List.map (fun b -> snd b.camera <> 0.) outcome.batches

let the_camera_moves_as_it_runs _ =
  let walk = asks ~camera:(lowers_at 1_000.) quiet silent in
  sends walk
    [
      went 160. (0.00, 1.00) 3000;
      went 1220. (0.00, 1.00) 1940;
      went 3320. (0.00, 0.00) 60000;
    ];
  says walk [];
  assert_that (downs walk) (elements_are [ is false; is true; is false ])

let the_camera_moves_with_a_new_way _ =
  let told = picture_at 1_000. (to_the_right ~start_ms:1_060.) in
  let walk = asks ~camera:(lowers_at 1_000.) quiet told in
  assert_that (downs walk) (elements_are [ is false; is true; is false ])

(* The camera is asked about the sticks that start a swap after the picture. *)
let the_camera_hears_when_a_way_starts _ =
  let heard = ref [] in
  let camera =
    Made_up_source.wishes_once (fun _ ~t_ms ~start_ms ->
        heard := (t_ms, start_ms) :: !heard;
        As_it_is)
  in
  let told = picture_at 1_000. (to_the_right ~start_ms:1_060.) in
  ignore (asks ~camera quiet told);
  let times = List.filter (fun (t_ms, _) -> t_ms = 1_060.) !heard in
  assert_that times (elements_are [ pair (near 1_060.) (near 1_220.) ])

(* {1 A Pokémon as it asks} *)

let batches n outcome = List.filteri (fun i _ -> i < n) outcome.batches

let a_turn_with_the_camera _ =
  let walk =
    asks ~camera:(lowers_at 1_000.) (seen_at 1_000. one_ahead) silent
  in
  assert_that (batches 2 walk)
    (elements_are [ went 160. (0.00, 1.00) 3000; went 1220. (0.26, 0.97) 1940 ])

(* The sticks sent for the camera were no turn: the next one need not wait. *)
let a_turn_soon_after_the_camera _ =
  let walk =
    asks ~camera:(lowers_at 1_000.) (seen_at 1_300. one_ahead) silent
  in
  assert_that (batches 3 walk)
    (elements_are
       [
         went 160. (0.00, 1.00) 3000;
         went 1220. (0.00, 1.00) 1940;
         went 1480. (0.26, 0.97) 1680;
       ])

let on_ahead (event : Source.event) : Source.answer =
  Run
    {
      stretch = Moves [ ahead 4_000 ];
      worked_out = { asked_ms = Source.at_ms event; start_ms = 1_060. };
    }

let a_turn_with_a_new_way _ =
  let told = picture_at 1_000. on_ahead in
  let walk = asks (seen_at 1_000. one_ahead) told in
  assert_that (batches 2 walk)
    (elements_are [ went 160. (0.00, 1.00) 3000; went 1220. (0.26, 0.97) 4000 ])

let a_turn_soon_after_a_new_way _ =
  let told = picture_at 1_000. on_ahead in
  let walk = asks (seen_at 1_350. one_ahead) told in
  assert_that (batches 3 walk)
    (elements_are
       [
         went 160. (0.00, 1.00) 3000;
         went 1220. (0.00, 1.00) 4000;
         went 1580. (0.26, 0.97) 3640;
       ])

let no_room_for_a_turn _ =
  let source = Made_up_source.source ~camera:Source.camera_left_alone silent in
  let room = Known_after_a_run.room 0.1 0.1 in
  let walk =
    walk (seen_at 1_000. one_ahead) (asking ~room source [ ahead 3_000 ])
  in
  assert_that (batches 2 walk)
    (elements_are
       [ went 160. (0.00, 1.00) 3000; went 3320. (0.00, 0.00) 60000 ])

(* {1 What comes up} *)

let talk = (9_000., Ok Interrupt.Talk_started)

let tilt_at_the_end outcome =
  Estimate.tilt outcome.estimate ~t_ms:outcome.ended_ms

(* On as it ran before: 2.1 s of its moves were left. *)
let on_after_a_battle _ =
  let walk = asks (stops_at [ over 1_000.; talk ]) silent |> ends_ok in
  sends walk
    [
      went 160. (0.00, 1.00) 3000;
      went 1320. (0.00, 1.00) 2100;
      went 3580. (0.00, 0.00) 60000;
    ];
  says walk [ "asked way: on after a wild battle." ];
  assert_that (tilt_at_the_end walk)
    (near
       (tilt_at_the_end
          { walk with estimate = Estimate.battle_over standing ~t_ms:1_160. }))

(* Whether it runs to the right after a battle whose end is told so. *)
let after_a_flee_told answer =
  let heard = ref [] in
  let source (event : Source.event) =
    match event with
    | Picture _ -> Source.Nothing_new
    | Battle_began at_ms ->
        heard := ("began", at_ms) :: !heard;
        Nothing_new
    | Fled at_ms ->
        heard := ("fled", at_ms) :: !heard;
        answer event
  in
  let walk = asks (stops_at [ over 1_000.; talk ]) source |> ends_ok in
  assert_that (List.rev !heard)
    (elements_are
       [
         pair (equal_to ~printer:Fun.id "began") (near 1_160.);
         pair (equal_to ~printer:Fun.id "fled") (near 1_160.);
         (* The talk. *)
         pair (equal_to ~printer:Fun.id "began") __;
       ]);
  List.exists (fun b -> fst b.stick > 0.5) walk.batches

let by_the_way_told_at_the_flee _ =
  assert_that (after_a_flee_told (to_the_right ~start_ms:1_060.)) (is true)

let gives_up_at_the_flee _ =
  assert_that (after_a_flee_told (fun _ -> Give_up "no edge")) (is false)

let at_the_end_at_the_flee _ =
  assert_that (after_a_flee_told (fun _ -> At_the_end)) (is false)

let the_camera_moves_after_a_flee _ =
  let walk =
    asks ~camera:(lowers_at 1_060.) (stops_at [ over 1_000.; talk ]) silent
  in
  assert_that (downs walk) (elements_are [ is false; is true; is false ]);
  let to_the_right event = to_the_right ~start_ms:1_160. event in
  let told : Source.event -> Source.answer = function
    | Fled _ as event -> to_the_right event
    | Picture _ | Battle_began _ -> Nothing_new
  in
  let walk =
    asks ~camera:(lowers_at 1_060.) (stops_at [ over 1_000.; talk ]) told
  in
  assert_that (downs walk) (elements_are [ is false; is true; is false ])

(* One each half second. *)
let battles n = List.init n (fun i -> over (float_of_int (500 * (i + 1))))

let the_ninth_battle_fails _ =
  let long = asks ~opening:20_000 in
  ignore (ends_ok (long (stops_at (battles 8 @ [ talk ])) silent));
  let walk = long (stops_at (battles 9)) silent in
  fails walk "leg_interrupted" ~saying:"8 wild battles";
  assert_that walk.batches (size_is 9)

let on_after_a_dialog _ =
  let walk = asks (stops_at [ calm 1_000.; talk ]) silent |> ends_ok in
  says walk [ "Pokémon dodging: resuming after unheld dialog, 2100 ms left." ]

(* As many battles as it may have, and a dialog among them. *)
let a_dialog_is_no_battle _ =
  let stops = (calm 250. :: battles 8) @ [ talk ] in
  ignore (ends_ok (asks ~opening:20_000 (stops_at stops) silent))

(* Its source hears of the flee where the overworld was last seen. *)
let a_battle_opens_as_it_ends _ =
  let fled_at = ref None in
  let corrects (event : Source.event) estimate =
    (match event with
    | Fled at_ms -> fled_at := Some (Estimate.at estimate ~t_ms:at_ms).y
    | Picture _ | Battle_began _ -> ());
    estimate
  in
  let source =
    Made_up_source.source ~corrects ~camera:Source.camera_left_alone silent
  in
  let script =
    {
      quiet with
      gone = (fun t_ms -> t_ms > 800. && t_ms < 5_000.);
      stops = [ over 5_000.; talk ];
    }
  in
  ignore (ends_ok (walk script (asking source [ ahead 1_000 ])));
  assert_that !fled_at (is_some_and (near 0.54))

let a_screen_nobody_knows _ =
  let script = { quiet with gone = (fun t_ms -> t_ms > 1_000.) } in
  let walk = asks script silent in
  fails walk "unknown_screen" ~saying:"in 40 s";
  assert_that walk.waits
    (elements_are [ equal_to ~printer:string_of_int 40_000 ])

let a_fall_fails_immediately _ =
  let script =
    { quiet with gone = (fun t_ms -> t_ms > 1_000.); fell_at = Some 1_500. }
  in
  let walk = asks script silent in
  fails walk "fell" ~saying:"fell off the path";
  assert_that walk.ended_ms (lt (module Float_ord) 3_000.)

let () =
  run_test_tt_main
    ("Dodge_sticks asking its way"
    >::: [
           "it takes the way told" >:: takes_the_way_told;
           "no way for a minute" >:: no_way_for_a_minute;
           "the source gives up" >:: the_source_gives_up;
           "its way is at its end" >:: its_way_is_at_its_end;
           "its source corrects the estimate"
           >:: its_source_corrects_the_estimate;
           "it takes a path told" >:: takes_a_path_told;
           "its course is told" >:: its_course_is_told;
           "it is told that it is downhill" >:: is_told_that_it_is_downhill;
           "the camera moves as it runs" >:: the_camera_moves_as_it_runs;
           "the camera moves with a new way" >:: the_camera_moves_with_a_new_way;
           "the camera hears when a way starts"
           >:: the_camera_hears_when_a_way_starts;
           "a turn with the camera" >:: a_turn_with_the_camera;
           "a turn soon after the camera" >:: a_turn_soon_after_the_camera;
           "a turn with a new way" >:: a_turn_with_a_new_way;
           "a turn soon after a new way" >:: a_turn_soon_after_a_new_way;
           "no room for a turn" >:: no_room_for_a_turn;
           "on after a battle" >:: on_after_a_battle;
           "by the way told at the flee" >:: by_the_way_told_at_the_flee;
           "the source gives up at the flee" >:: gives_up_at_the_flee;
           "at the end at the flee" >:: at_the_end_at_the_flee;
           "the camera moves after a flee" >:: the_camera_moves_after_a_flee;
           "the ninth battle fails" >:: the_ninth_battle_fails;
           "on after a dialog" >:: on_after_a_dialog;
           "a dialog is no battle" >:: a_dialog_is_no_battle;
           "a battle opens as it ends" >:: a_battle_opens_as_it_ends;
           "a screen nobody knows" >:: a_screen_nobody_knows;
           "a fall fails immediately" >:: a_fall_fails_immediately;
         ])
