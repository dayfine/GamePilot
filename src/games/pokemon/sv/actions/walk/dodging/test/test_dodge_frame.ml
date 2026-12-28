(* Sv_dodging.Dodge_frame: what one frame of a walk comes to. The walks run along
   a straight line, up the plane from its origin. *)
open OUnit2
open Matchers
open Made_up_walk
open Known_after_a_run
open Made_up_state
module Frame = Sv_dodging.Dodge_frame
module Ground = Sv_dodging.Dodge_ground

let near v = float_equal ~epsilon:0.01 v
let is want = equal_to ~printer:string_of_bool want

(* Neither looked at nor read. *)
let unread : Sv_avoid.Seen_on_run.t =
  { things = None; ground = None; ground_motion = Sv_avoid.Visual_stall.unread }

let looked things = { unread with things = Some things }

let on_frame ?(room = unknown) ?(estimate = running) ?(batch = batch)
    ?(t_ms = 2_400.) seen walk =
  Frame.on_frame ~room estimate batch walk ~t_ms seen

let asks_for deg =
  field (fun (after : Frame.weighed) -> after.walk.turn.want) (near deg)

let due want = field (fun (after : Frame.weighed) -> after.turn_due) (is want)

(* Sent with this turn at [at_ms], as its last frame asked. *)
let sent_with deg ~at_ms (walk : Walk.state) =
  let turn = Batch_turn.turned (Batch_turn.wants walk.turn deg) ~at_ms in
  { walk with turn }

let straight = walking (after_seeing nothing_seen)

(* {1 What a frame shows} *)

let turns_from_one_it_shows _ =
  let after = on_frame (looked one_ahead) straight in
  assert_that after (all_of [ asks_for 15.; due true ]);
  assert_that (Planned.dodging after.walk.known.plan) (is true)

let on_with_nothing_there _ =
  assert_that
    (on_frame (looked nothing_seen) straight)
    (all_of [ asks_for 0.; due false ])

let a_look_from_before_its_sticks_says_nothing _ =
  let from began_ms =
    on_frame ~batch:{ batch with began_ms } (looked one_ahead) straight
  in
  assert_that (from 2_400.) (asks_for 15.);
  assert_that (from 2_401.) (asks_for 0.)

let what_was_seen_holds_with_no_look _ =
  assert_that (on_frame unread dodging) (asks_for 45.)

(* The batch rests from 2 s on, where the player looks the camera's way. *)
let no_dodge_while_the_stick_sent_rests _ =
  let rest = { (ahead 8_000) with y = 0. } in
  let resting = { batch with sent = [ ahead 2_000; rest ] } in
  let at began_ms =
    on_frame ~batch:{ resting with began_ms } (looked one_ahead) straight
  in
  assert_that (at 0.) (asks_for 0.);
  assert_that (at 500.) (asks_for 15.)

let off_line (after : Frame.weighed) = Line.off_line after.walk.known.walk

(* 2.4 s at 30 degrees to the right, the first 0.1 s to get going. *)
let the_place_is_brought_on _ =
  let turned = Sv_dodging.Stick_turns.turned_moves 30. moves in
  let estimate = sent ~from_ms:0. turned standing in
  let after = on_frame ~estimate unread (held 30. straight) in
  assert_that (off_line after) (near 1.15)

(* Its sticks point 30 degrees to the right themselves, and are turned by 30. *)
let by_the_stick_sent_and_its_turn _ =
  let sent = Sv_dodging.Stick_turns.turned_moves 30. moves in
  let batch = { batch with sent } in
  let after = on_frame ~batch unread (held 30. straight) in
  let on =
    Known.moved_on running straight.known ~to_ms:2_400.
      ~stick:(List.hd sent |> fun move -> (move.x, move.y))
      ~deg:30.
  in
  assert_that (after.walk.known.walk = on.walk) (is true)

let wall_left = Made_up_ground.reading ~left_hazard:true 0.9 0.9 0.9

(* It ran 0.6 s to the right at first, so that its own way leads left. *)
let to_the_right =
  sent ~from_ms:0.
    [ { (ahead 600) with x = 1.; y = 0. }; ahead 60_000 ]
    standing

let right_of_it =
  Known.start Sv_motion.Loop_delays.on_console (Line.start ~length:20.)
    ~ground:[] ~at_ms:0.
  |> Known.moved_on to_the_right ~to_ms:2_200. ~stick:(0., 1.) ~deg:0.
  |> walking

let on_the_right = on_frame ~estimate:to_the_right

let weighs_the_ground_it_shows _ =
  let shown = { (looked nothing_seen) with ground = Some wall_left } in
  assert_that (on_the_right (looked nothing_seen) right_of_it) (asks_for (-10.));
  let after = on_the_right shown right_of_it in
  assert_that after (asks_for 0.);
  assert_that
    (Ground.turn after.walk.ground after.walk.known ~began_ms:0. ~t_ms:2_600.
       ~want:(-10.))
    (near 0.)

let keeps_its_way_on_open_ground _ =
  let open_ground = Made_up_ground.reading 0.9 0.9 0.9 in
  let shown = { (looked nothing_seen) with ground = Some open_ground } in
  assert_that (on_the_right shown right_of_it) (asks_for (-10.))

let leans_right = { unread with ground = Some Made_up_ground.open_right }

(* The ground was looked at last as only its right was clear. *)
let only_the_newest_ground_is_weighed _ =
  let ground = leans_right.ground in
  let leant = on_the_right { (looked nothing_seen) with ground } right_of_it in
  assert_that leant (asks_for 10.);
  let open_ground = Some (Made_up_ground.reading 0.9 0.9 0.9) in
  assert_that
    (on_the_right { unread with ground = open_ground } leant.walk)
    (asks_for (-10.))

let the_ground_holds_with_no_look_at_it _ =
  let walled =
    on_the_right { unread with ground = Some wall_left } right_of_it
  in
  assert_that (on_the_right (looked nothing_seen) walled.walk) (asks_for 0.)

let wall_right = Made_up_ground.reading ~right_hazard:true 0.9 0.9 0.9

let a_dodge_stands_over_the_ground _ =
  assert_that
    (on_frame { unread with ground = Some wall_right } dodging)
    (asks_for 45.)

(* Looks that lean to the right count on after an even one. *)
let the_ground_seen_before_counts _ =
  let look (after : Frame.weighed) (left, right) =
    let ground = Some (Made_up_ground.reading left 0.2 right) in
    on_the_right { unread with ground } after.walk
  in
  let first = on_the_right unread right_of_it in
  let centres (after : Frame.weighed) =
    Ground.centres after.walk.ground after.walk.known
  in
  let leaning = look first (0.1, 0.9) in
  assert_that (centres (look leaning (0.9, 0.9))) (is true);
  assert_that (centres (look first (0.9, 0.9))) (is false)

let its_own_way_waits_for_its_sticks _ =
  let away = on_the_right (looked nothing_seen) right_of_it in
  let walk = { away.walk with turn = Batch_turn.wants away.walk.turn 7. } in
  let from began_ms =
    on_the_right ~batch:{ batch with began_ms } ~t_ms:2_600.
      (looked nothing_seen) walk
  in
  assert_that (from 2_600.) (asks_for (-10.));
  assert_that (from 2_601.) (asks_for 7.)

let the_room_ends_a_dodge_before_its_sticks _ =
  let after =
    on_frame ~room:(room 0.1 0.1)
      ~batch:{ batch with began_ms = 2_401. }
      (looked one_ahead)
      (held 45. (walking ~want:45. dodging.known))
  in
  assert_that after (asks_for 0.)

let not_centred_before_its_sticks _ =
  let from began_ms =
    on_the_right ~batch:{ batch with began_ms } leans_right right_of_it
  in
  assert_that (from 2_400.) (asks_for 10.);
  assert_that (from 2_401.) (asks_for 0.)

(* The camera was pushed from the start. *)
let the_tilt_is_counted_up_to_the_frame _ =
  let pushed = sent ~from_ms:0. [ ahead ~camera:(0., 1.) 60_000 ] standing in
  let after = on_frame ~estimate:pushed unread straight in
  let tilt_at estimate t_ms = Estimate.tilt estimate ~t_ms in
  let shown = tilt_at pushed 2_220. in
  assert_that (Float.abs (shown -. tilt_at pushed 0.) > 1.) (is true);
  assert_that (tilt_at after.estimate 0.) (near shown)

(* {1 Pressed against a rock} *)

let stands = { unread with ground_motion = Made_up_ground.stands }

(* Frames 200 ms apart, from 2.2 s. *)
let rec frames seen ~to_ms (after : Frame.weighed) ~t_ms =
  if t_ms > to_ms then after
  else
    let next = on_frame ~estimate:after.estimate ~t_ms seen after.walk in
    frames seen ~to_ms next ~t_ms:(t_ms +. 200.)

let held_up ?ground ~to_ms walk =
  frames { stands with ground } ~to_ms ~t_ms:2_200.
    { estimate = running; walk; turn_due = false }

let along estimate = (Estimate.at estimate ~t_ms:3_200.).y

let turns_from_a_rock_at_once _ =
  let walk = sent_with 0. ~at_ms:3_000. straight in
  let before = held_up ~to_ms:3_000. walk in
  assert_that before (all_of [ asks_for 0.; due false ]);
  assert_that (along before.estimate) (near 3.1);
  let after = held_up ~to_ms:3_200. walk in
  assert_that after (all_of [ asks_for 120.; due true ]);
  assert_that (along after.estimate)
    (near (along (Estimate.held running ~from_ms:2_200. ~to_ms:3_200.)));
  assert_that (along after.estimate) (near 2.2)

let a_rock_stands_over_the_ground _ =
  let after = held_up ~ground:wall_right ~to_ms:3_200. straight in
  assert_that after (asks_for 120.)

(* {1 When a turn stops the batch} *)

let waits_for_the_turn_before_it _ =
  let after at_ms =
    on_frame (looked one_ahead) (sent_with 0. ~at_ms straight)
  in
  assert_that (after 1_900.) (due true);
  assert_that (after 1_901.) (all_of [ asks_for 15.; due false ])

(* The dodge asks for 45 degrees. *)
let not_for_a_small_change _ =
  let from deg = on_frame unread (sent_with deg ~at_ms:0. dodging) in
  assert_that (from 30.) (all_of [ asks_for 45.; due true ]);
  assert_that (from 31.) (all_of [ asks_for 45.; due false ])

let back_to_its_line_from_any_turn _ =
  let after = on_frame unread (sent_with 3. ~at_ms:0. straight) in
  assert_that after (all_of [ asks_for 0.; due true ])

(* The ground asks for 10 degrees, on open ground to the right. *)
let for_less_while_centring _ =
  let from deg =
    on_the_right leans_right (sent_with deg ~at_ms:0. right_of_it)
  in
  assert_that (from 5.) (all_of [ asks_for 10.; due true ]);
  assert_that (from 6.) (all_of [ asks_for 10.; due false ])

(* A "!" straight ahead with no Pokémon seen under it: the widest turn. *)
let marked =
  let alert : Sv_avoid.Things_seen.alert = { bearing_deg = 0.; under = None } in
  { nothing_seen with alert = Some alert }

let at_once_from_a_mark _ =
  let after = on_frame (looked marked) (sent_with 0. ~at_ms:2_399. straight) in
  assert_that (Float.abs after.walk.turn.want) (near 45.);
  assert_that after (due true)

(* It ran to the right as it noticed the "!", which asks for the left. *)
let no_quick_change_of_side_in_one_flight _ =
  let known = (on_frame (looked marked) straight).walk.known in
  let against = sent_with 45. ~at_ms:2_300. (walking known) in
  let fled_before = { batch with plan_before = known.plan } in
  assert_that
    (on_frame ~t_ms:2_500. unread against)
    (all_of [ asks_for (-45.); due true ]);
  assert_that
    (on_frame ~batch:fled_before ~t_ms:2_500. unread against)
    (due false);
  assert_that
    (on_frame ~batch:fled_before ~t_ms:2_800. unread against)
    (due true)

let at_once_out_of_its_room _ =
  let just_turned = sent_with 45. ~at_ms:2_399. dodging in
  assert_that (on_frame unread just_turned) (due false);
  assert_that
    (on_frame ~room:(room 0.1 0.1) unread just_turned)
    (all_of [ asks_for 0.; due true ]);
  let hardly_turned = sent_with 4. ~at_ms:2_399. dodging in
  assert_that
    (on_frame ~room:(room 0.1 0.1) unread hardly_turned)
    (all_of [ asks_for 0.; due false ])

(* {1 For the log} *)

let text (after : Frame.weighed) =
  Frame.turn_text after.walk ~left_ms:1_200 ~at_ms:2_400.

let says want = equal_to ~printer:Fun.id want

let the_turn_in_words _ =
  assert_that
    (text (on_frame (looked nothing_seen) straight))
    (says
       "Pokémon dodging: running on along the line at 0 deg (0.0 s off the \
        line), 1200 ms left. No Pokémon believed.");
  assert_that
    (text (on_the_right (looked nothing_seen) right_of_it))
    (says
       "Pokémon dodging: on the way back at -10 deg (0.6 s off the line), 1200 \
        ms left. No Pokémon believed.");
  assert_that
    (text (on_the_right leans_right right_of_it))
    (contains_substring "away from the line at 10 deg (0.6 s off the line)");
  assert_that
    (text (on_frame unread dodging))
    (says
       "Pokémon dodging: turning 45 deg (0.0 s off the line), 1200 ms left. \
        Believed: 1.6 s ahead -0.2 right.");
  assert_that
    (text (on_frame (looked marked) straight))
    (contains_substring "a Pokémon noticed us, running from it at");
  let long_after = on_frame (looked marked) straight in
  assert_that
    (Frame.turn_text long_after.walk ~left_ms:0 ~at_ms:4_000.)
    (not_ (contains_substring "noticed us"));
  assert_that
    (Frame.turn_text (held_up ~to_ms:3_200. straight).walk ~left_ms:0
       ~at_ms:3_200.)
    (contains_substring "turning from it to the right at 120 deg")

let suite =
  "dodge frame"
  >::: [
         "turns from one it shows" >:: turns_from_one_it_shows;
         "on with nothing there" >:: on_with_nothing_there;
         "a look from before its sticks says nothing"
         >:: a_look_from_before_its_sticks_says_nothing;
         "what was seen holds with no look" >:: what_was_seen_holds_with_no_look;
         "no dodge while the stick sent rests"
         >:: no_dodge_while_the_stick_sent_rests;
         "the place is brought on" >:: the_place_is_brought_on;
         "by the stick sent and its turn" >:: by_the_stick_sent_and_its_turn;
         "keeps its way on open ground" >:: keeps_its_way_on_open_ground;
         "only the newest ground is weighed"
         >:: only_the_newest_ground_is_weighed;
         "the ground holds with no look at it"
         >:: the_ground_holds_with_no_look_at_it;
         "a dodge stands over the ground" >:: a_dodge_stands_over_the_ground;
         "a rock stands over the ground" >:: a_rock_stands_over_the_ground;
         "the ground seen before counts" >:: the_ground_seen_before_counts;
         "its own way waits for its sticks" >:: its_own_way_waits_for_its_sticks;
         "the room ends a dodge before its sticks"
         >:: the_room_ends_a_dodge_before_its_sticks;
         "weighs the ground it shows" >:: weighs_the_ground_it_shows;
         "not centred before its sticks" >:: not_centred_before_its_sticks;
         "the tilt is counted up to the frame"
         >:: the_tilt_is_counted_up_to_the_frame;
         "turns from a rock at once" >:: turns_from_a_rock_at_once;
         "waits for the turn before it" >:: waits_for_the_turn_before_it;
         "not for a small change" >:: not_for_a_small_change;
         "back to its line from any turn" >:: back_to_its_line_from_any_turn;
         "for less while centring" >:: for_less_while_centring;
         "at once from a mark" >:: at_once_from_a_mark;
         "no quick change of side in one flight"
         >:: no_quick_change_of_side_in_one_flight;
         "at once out of its room" >:: at_once_out_of_its_room;
         "the turn in words" >:: the_turn_in_words;
       ]

let () = run_test_tt_main suite
