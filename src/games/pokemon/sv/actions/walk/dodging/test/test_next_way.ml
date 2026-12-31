(* Sv_dodging.Next_way: when the way a source gives is taken. The source is made
   up: it answers by the event's time. *)
open OUnit2
open Matchers
open Made_up_walk
open Made_up_source
module Next = Sv_dodging.Next_way
module Source = Sv_dodging.Way_source

(* A walk that has sent these sticks, its source answering by the time. *)
type asking = { mutable next : Next.t; estimate : Estimate.t }

let asks ?sent:(moves = [ ahead 9_000 ])
    ?(camera = Sv_ways.Path_sticks.As_it_is) answer =
  let camera = wishes_once (fun _ ~t_ms:_ ~start_ms:_ -> camera) in
  {
    next = Next.make (source ~camera (fun event -> answer (Source.at_ms event)));
    estimate = sent ~from_ms:0. moves standing;
  }

let on asking event =
  let heard = Next.on asking.next asking.estimate event in
  asking.next <- heard.next;
  heard.due

let news asking = fst (Next.news asking.next)
let picture t_ms : Source.event = Picture { seq = 0; t_ms; probes = [] }

let way ~asked_ms ~start_ms : Source.answer =
  Run { stretch = Moves [ ahead 4_000 ]; worked_out = { asked_ms; start_ms } }

(* Asked every 100 ms: the first time that answers anything but to run on. *)
let first_due ?(from_ms = 0.) next =
  let rec at t_ms =
    if t_ms > 8_000. then None
    else
      match on next (picture t_ms) with
      | Next.Run_on -> at (t_ms +. 100.)
      | due -> Some (t_ms, due)
  in
  at from_ms

let taken_at want =
  is_some_and
    (matching ~msg:"no way taken"
       (function t, Next.Take _ -> Some t | _ -> None)
       (float_equal want))

(* A source whose answer is given once, at this time. *)
let once at_ms answer t_ms : Source.answer =
  if t_ms = at_ms then answer else Nothing_new

let taken_from_its_start_on _ =
  let next = asks (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (first_due next) (taken_at 1_400.);
  assert_that (news next) (size_is 1);
  assert_that (first_due ~from_ms:1_500. next) is_none

let a_slow_answer_is_taken_when_it_comes _ =
  let next = asks (once 1_500. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (first_due next) (taken_at 1_500.)

let dropped ?from_ms source why =
  let next = asks source in
  assert_that (first_due ?from_ms next) is_none;
  assert_that (news next) (elements_are [ equal_to (Next.Dropped why) ])

(* As late, or as old, as a way may be. *)
let just_in_time _ =
  let taken at_ms ~start_ms =
    let next = asks (once at_ms (way ~asked_ms:1_000. ~start_ms)) in
    assert_that (first_due ~from_ms:at_ms next) (taken_at at_ms)
  in
  taken 1_650. ~start_ms:1_350.;
  taken 4_500. ~start_ms:4_400.

let too_late_or_too_old _ =
  dropped
    (once 2_000. (way ~asked_ms:1_000. ~start_ms:1_350.))
    (Next.Too_late 650.);
  dropped ~from_ms:1_670.
    (once 1_670. (way ~asked_ms:1_000. ~start_ms:1_350.))
    (Next.Too_late 320.);
  dropped
    (once 5_000. (way ~asked_ms:1_000. ~start_ms:5_000.))
    (Next.Too_old 4_000.)

(* A path worked out at 1 s to begin at 1.35, this far to the side of where the
   walk will be. *)
let path ~aside =
  let estimate = (asks (fun _ -> Source.Nothing_new)).estimate in
  let pose = Estimate.at estimate ~t_ms:1_350. in
  let from = { pose with x = pose.x +. aside } in
  let path =
    Sv_ways.Planned_path.straight Turns from ~heading:0. ~for_ms:2_000
  in
  Source.Run
    {
      stretch = Path path;
      worked_out = { asked_ms = 1_000.; start_ms = 1_350. };
    }

let a_path_from_elsewhere _ =
  assert_that
    (first_due (asks (once 1_000. (path ~aside:0.2))))
    (taken_at 1_400.);
  dropped (once 1_000. (path ~aside:0.3)) Next.From_elsewhere;
  dropped (once 2_000. (path ~aside:0.3)) Next.From_elsewhere

(* Not kept until its start: another may be worked out at once. *)
let dropped_before_its_start _ =
  let next = asks (once 1_000. (path ~aside:0.3)) in
  assert_that (on next (picture 1_000.)) (equal_to Next.Run_on);
  assert_that (news next)
    (elements_are [ equal_to (Next.Dropped From_elsewhere) ])

(* It fits when it is given; then the player is found to be elsewhere, before the
   path's start. *)
let dropped_while_it_waits _ =
  let next = asks (once 1_000. (path ~aside:0.)) in
  assert_that (on next (picture 1_000.)) (equal_to Next.Run_on);
  assert_that (news next) is_empty;
  let was = Estimate.at next.estimate ~t_ms:1_100. in
  let estimate =
    Estimate.set_down next.estimate ~error:0. ~t_ms:1_100.
      { was with x = was.x +. 0.4 }
  in
  let moved = { next with estimate } in
  assert_that (on moved (picture 1_200.)) (equal_to Next.Run_on);
  assert_that
    (fst (Next.news moved.next))
    (elements_are [ equal_to (Next.Dropped From_elsewhere) ])

let from_before_a_battle _ =
  let next = asks (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_100.)) in
  assert_that (on next (picture 1_000.)) (equal_to Next.Run_on);
  assert_that (on next (Fled 1_050.)) (equal_to Next.Run_on);
  assert_that (first_due ~from_ms:1_100. next) is_none;
  assert_that (news next) is_empty

(* Its picture shows where the player was before the battle. *)
let an_answer_from_before_the_flee _ =
  let next = asks (once 1_100. (way ~asked_ms:900. ~start_ms:1_100.)) in
  assert_that (on next (Fled 1_000.)) (equal_to Next.Run_on);
  assert_that (first_due ~from_ms:1_100. next) is_none;
  assert_that (news next)
    (elements_are [ equal_to (Next.Dropped Before_the_flee) ])

(* A flee's own answer has to be from its time or later, and is never the walk's
   end. *)
let what_a_flee_does_not_take _ =
  let says answer ~news:said =
    let next = asks (once 1_000. answer) in
    assert_that (on next (Fled 1_000.)) (equal_to Next.Run_on);
    assert_that (news next) (elements_are (List.map equal_to said))
  in
  says (way ~asked_ms:999. ~start_ms:1_100.) ~news:[];
  says (Give_up "no edge") ~news:[];
  says At_the_end ~news:[];
  says (Unknown "no edge") ~news:[ Next.Not_known "no edge" ]

(* The later way stands in the place of the one that waits. *)
let a_later_way_takes_its_place _ =
  let answer t_ms =
    if t_ms = 0. then way ~asked_ms:0. ~start_ms:500.
    else if t_ms = 200. then way ~asked_ms:200. ~start_ms:700.
    else Source.Nothing_new
  in
  let next = asks answer in
  assert_that (first_due next) (taken_at 700.);
  assert_that (news next) (size_is 1)

(* The player stands: its start is not waited for. *)
let a_way_at_once_after_a_battle _ =
  let next = asks (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (on next (Fled 1_000.))
    (matching ~msg:"not as given"
       (function
         | Next.Take { stretch = Moves moves; _ } -> Some moves | _ -> None)
       (size_is 1))

(* A source slow to answer: the way it then gives is asked for at the flee's own
   time. *)
let a_way_at_a_picture_after_a_battle _ =
  let next = asks (once 1_400. (way ~asked_ms:1_000. ~start_ms:1_350.)) in
  assert_that (on next (Fled 1_000.)) (equal_to Next.Run_on);
  assert_that (first_due ~from_ms:1_100. next) (taken_at 1_400.)

(* The camera is pushed until 1.2 s, the way starts at 1.1. *)
let not_while_the_camera_is_pushed _ =
  let answer = once 1_000. (way ~asked_ms:900. ~start_ms:1_100.) in
  let pushed camera =
    let sent = [ ahead 1_000; ahead ~camera 200; ahead 9_000 ] in
    assert_that (first_due (asks ~sent answer)) (taken_at 1_200.)
  in
  pushed (0.5, 0.);
  pushed (0., 0.5)

(* The way it waited for still holds, and the reason is said once. *)
let not_known_runs_on _ =
  let source t_ms =
    if t_ms = 0. then way ~asked_ms:0. ~start_ms:500.
    else Source.Unknown "no edge"
  in
  let next = asks source in
  assert_that (first_due next) (taken_at 500.);
  assert_that (first_due ~from_ms:600. next) is_none;
  assert_that (news next)
    (elements_are
       (List.map equal_to
          [
            Next.Not_known "no edge";
            Taken
              { at_ms = 500.; worked_out = { asked_ms = 0.; start_ms = 500. } };
          ]))

(* Once a way is known, the same reason is news again. *)
let not_known_again _ =
  let answer t_ms =
    if t_ms = 200. then way ~asked_ms:200. ~start_ms:200.
    else Source.Unknown "no edge"
  in
  let next = asks answer in
  List.iter
    (fun t_ms -> ignore (on next (picture t_ms)))
    [ 0.; 100.; 200.; 300. ];
  let said, after = Next.news next.next in
  assert_that said
    (elements_are
       (List.map equal_to
          [
            Next.Not_known "no edge";
            Taken
              {
                at_ms = 200.;
                worked_out = { asked_ms = 200.; start_ms = 200. };
              };
            Not_known "no edge";
          ]));
  assert_that (fst (Next.news after)) is_empty

let not_known_again_after_a_flee _ =
  let answer t_ms =
    if t_ms = 200. then way ~asked_ms:200. ~start_ms:200.
    else Source.Unknown "no edge"
  in
  let next = asks answer in
  ignore (on next (picture 100.));
  ignore (on next (Fled 200.));
  ignore (on next (picture 300.));
  assert_that (news next) (size_is 3)

let told_in_the_log _ =
  let told news = Next.text news in
  assert_that
    (List.map told
       [
         Taken
           {
             at_ms = 1_400.;
             worked_out = { asked_ms = 900.; start_ms = 1_350. };
           };
         Dropped Before_the_flee;
         Dropped (Too_old 3_600.);
         Dropped (Too_late 350.);
         Dropped From_elsewhere;
         Not_known "no edge";
       ])
    (equal_to
       [
         "the next way at 1400 ms: 50 late, by the picture of 900.";
         "the next way is dropped: its picture is from before the battle was \
          over.";
         "the next way is dropped: its picture is 3600 ms old.";
         "the next way is dropped: it comes 350 ms late.";
         "the next way is dropped: the walk will not be where it begins.";
         "no way known: no edge.";
       ]
       ~printer:(String.concat "\n"))

let the_source_gives_up _ =
  let next = asks (once 700. (Give_up "no edge for 5 s")) in
  assert_that (first_due next)
    (is_some_and
       (matching ~msg:"not lost"
          (function _, Next.Lost why -> Some why | _ -> None)
          (equal_to ~printer:Fun.id "no edge for 5 s")))

let the_source_is_at_the_end _ =
  let next = asks (once 700. At_the_end) in
  assert_that (first_due next) (is_some_and (equal_to (700., Next.At_the_end)))

(* What runs is not sent anew for the camera while a way waits, or while the
   camera is pushed until the new sticks would start; the camera is then not
   asked, and wishes the same later. One asked wishes nothing after. *)
let the_camera_waits_for_what_is_under_way _ =
  let tilt = Sv_ways.Path_sticks.Tilt { by = -6.; from = 24. } in
  let wished ?sent ask =
    let next = asks ?sent ~camera:tilt ask in
    ignore (on next (picture 1_000.));
    let t_ms = 1_000. and start_ms = 1_160. in
    let now, after =
      Next.camera_meanwhile next.next next.estimate ~t_ms ~start_ms
    in
    (now, fst (Next.camera after next.estimate ~t_ms ~start_ms))
  in
  let asked = equal_to (tilt, Sv_ways.Path_sticks.As_it_is)
  and unasked = equal_to (Sv_ways.Path_sticks.As_it_is, tilt) in
  let nothing _ = Source.Nothing_new in
  assert_that (wished nothing) asked;
  assert_that
    (wished (once 1_000. (way ~asked_ms:1_000. ~start_ms:1_350.)))
    unasked;
  let pushed_from ms camera =
    wished ~sent:[ ahead ms; ahead ~camera 200; ahead 9_000 ] nothing
  in
  assert_that (pushed_from 1_100 (0.5, 0.)) unasked;
  assert_that (pushed_from 1_160 (0., 0.5)) unasked;
  assert_that (pushed_from 1_161 (0.5, 0.)) asked

(* What the source and its camera are asked with, and what the walk gets. *)
let what_it_passes_on _ =
  let box : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let probe id = Wire.color_stats_probe ~id ~box ~delivery:Latest in
  let tilt = Sv_ways.Path_sticks.Tilt { by = -6.; from = 24. } in
  let wish _ ~on_level_ground ~downhill ~t_ms ~start_ms =
    let asked =
      on_level_ground ~t_ms:7. && downhill && t_ms = 1_000. && start_ms = 1_160.
    in
    ( (if asked then tilt else Sv_ways.Path_sticks.As_it_is),
      Source.camera_left_alone )
  in
  let camera : Source.camera =
    { Source.camera_left_alone with probes = [ probe "camera" ]; wish }
  in
  let beside : Sv_rules.Route_legs.beside =
    { left = Some Drop; right = Some Wall }
  in
  let made : Source.t =
    {
      (source ~camera (fun _ -> Source.Nothing_new)) with
      probes = [ probe "way" ];
      course = (fun _ ~t_ms -> Some (t_ms +. 1.));
      on_level_ground = (fun _ ~t_ms -> t_ms = 7.);
      downhill = true;
      beside;
      ground = [ (3., 0.5) ];
    }
  in
  let next = Next.make made in
  let asked next = Next.camera next standing ~t_ms:1_000. ~start_ms:1_160. in
  let wished, after = asked next in
  assert_that (Source.probes made) (equal_to [ probe "way"; probe "camera" ]);
  assert_that (Next.ground next) (equal_to [ (3., 0.5) ]);
  assert_that (Next.beside next) (equal_to beside);
  assert_that
    (Next.course next standing ~t_ms:4.)
    (is_some_and (float_equal 5.));
  assert_that wished (equal_to tilt);
  assert_that
    (fst (Next.camera_meanwhile next standing ~t_ms:1_000. ~start_ms:1_160.))
    (equal_to tilt);
  assert_that (fst (asked after)) (equal_to Sv_ways.Path_sticks.As_it_is)

(* A source and a camera that count their events, and a source that puts the
   player as far along. *)
let each_event_gives_the_next _ =
  let along n : Sv_motion.Goal_walk.pose = { x = 0.; y = n; heading = 0. } in
  let rec camera n : Source.camera =
    let wish _ ~on_level_ground:_ ~downhill:_ ~t_ms:_ ~start_ms:_ =
      (Sv_ways.Path_sticks.Tilt { by = n; from = 24. }, camera n)
    in
    { probes = []; on = (fun _ -> camera (n +. 1.)); wish }
  in
  let rec counts n : Source.t =
    {
      (source ~camera:(camera 0.) (fun _ -> Source.Nothing_new)) with
      ground = [ (n, 0.) ];
      on =
        (fun estimate event ->
          let t_ms = Source.at_ms event and n = n +. 1. in
          let estimate = Estimate.set_down estimate ~error:0. ~t_ms (along n) in
          { answer = Nothing_new; estimate; next = counts n });
    }
  in
  let heard event next = Next.on next standing event in
  let first = heard (picture 100.) (Next.make (counts 0.)) in
  let second = heard (Fled 200.) first.next in
  assert_that (Next.ground second.next) (equal_to [ (2., 0.) ]);
  assert_that (Estimate.at second.estimate ~t_ms:200.) (equal_to (along 2.));
  assert_that
    (fst (Next.camera second.next standing ~t_ms:200. ~start_ms:360.))
    (equal_to (Sv_ways.Path_sticks.Tilt { by = 2.; from = 24. }))

(* The camera hears of each event before the source does. A battle's beginning
   takes no way, whatever the source says to it. *)
let one_way_in_for_every_event _ =
  let heard = ref [] in
  let hears who event = heard := (who, event) :: !heard in
  let answer event =
    hears "source" event;
    let at_ms = Source.at_ms event in
    way ~asked_ms:at_ms ~start_ms:at_ms
  in
  let rec camera : Source.camera =
    {
      Source.camera_left_alone with
      on =
        (fun event ->
          hears "camera" event;
          camera);
    }
  in
  let next =
    { next = Next.make (source ~camera answer); estimate = standing }
  in
  let began = Source.Battle_began 2_000. and fled = Source.Fled 3_000. in
  assert_that (on next began) (equal_to Next.Run_on);
  assert_that (on next fled)
    (matching ~msg:"not taken"
       (function Next.Take _ -> Some () | _ -> None)
       (equal_to ()));
  assert_that (List.rev !heard)
    (equal_to
       [
         ("camera", began); ("source", began); ("camera", fled); ("source", fled);
       ])

let () =
  run_test_tt_main
    ("next way"
    >::: [
           "taken from its start on" >:: taken_from_its_start_on;
           "a slow answer is taken when it comes"
           >:: a_slow_answer_is_taken_when_it_comes;
           "just in time" >:: just_in_time;
           "too late or too old" >:: too_late_or_too_old;
           "an answer from before the flee" >:: an_answer_from_before_the_flee;
           "what a flee does not take" >:: what_a_flee_does_not_take;
           "a later way takes its place" >:: a_later_way_takes_its_place;
           "not known again" >:: not_known_again;
           "not known again after a flee" >:: not_known_again_after_a_flee;
           "each event gives the next" >:: each_event_gives_the_next;
           "told in the log" >:: told_in_the_log;
           "what it passes on" >:: what_it_passes_on;
           "a path from elsewhere" >:: a_path_from_elsewhere;
           "dropped before its start" >:: dropped_before_its_start;
           "dropped while it waits" >:: dropped_while_it_waits;
           "from before a battle" >:: from_before_a_battle;
           "at once after a battle" >:: a_way_at_once_after_a_battle;
           "at a picture after a battle" >:: a_way_at_a_picture_after_a_battle;
           "not while the camera is pushed" >:: not_while_the_camera_is_pushed;
           "the camera waits for what is under way"
           >:: the_camera_waits_for_what_is_under_way;
           "one way in for every event" >:: one_way_in_for_every_event;
           "not known runs on" >:: not_known_runs_on;
           "the source gives up" >:: the_source_gives_up;
           "the source is at the end" >:: the_source_is_at_the_end;
         ])
