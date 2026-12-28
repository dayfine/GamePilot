(* Every walk on timed sticks that would flee a wild battle dodges a wild Pokémon
   in its way and comes back to its line: played through the live race on a
   scripted daemon ({!Scripted_meadow}). *)

open OUnit2
open Matchers
open Scripted_meadow

let move ?(right = (0., 0.)) x y hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = right; hold_ms; jump = false; dash = false }

let off_the_centre m = List.filter (fun p -> p.left <> (0., 0.)) m.played
let forward ms = [ move 0. 1. ms ]
let run_ms = 8_000

(* A battle starts this near. *)
let contact = 0.15
let quiet _ = ()
let above = gt (module Float_ord)
let below = lt (module Float_ord)
let log_text m = String.concat "\n" (List.rev m.lines)
let ends_ok ?until m ~wild moves = assert_that (walk ?until m ~wild moves) is_ok

let off_line_most m =
  List.fold_left (fun a p -> Float.max a (Float.abs (fst p.left))) 0. m.played

let dodged m =
  assert_that m.nearest (above contact);
  assert_that (off_line_most m) (above 0.2)

let passed_and_back m =
  dodged m;
  assert_that m.world.player.x (float_equal ~epsilon:0.2 0.)

(* The sticks of the one batch the walk sent. *)
let only_batch m =
  let batch = function
    | _, Wire.Submit { commands; _ } | _, Cancel_then { commands; _ } ->
        Some commands
    | _ -> None
  in
  let stick = function
    | Wire.Press { left_stick; hold_ms; _ } ->
        Some ((left_stick :> (float * float) option), hold_ms)
    | Wait _ -> None
  in
  List.filter_map batch m.calls |> List.map (List.filter_map stick)

let one_stick_held (x, y) ~ms =
  elements_are
    [
      elements_are
        [
          pair
            (is_some_and (pair (float_equal x) (float_equal y)))
            (equal_to ms);
        ];
    ]

let goes_round_and_back wild _ =
  let m = make ~others:[ attacker () ] quiet in
  ends_ok m ~wild (forward run_ms);
  passed_and_back m;
  assert_that (let_go_ms m) is_empty

let companions_change_nothing _ =
  let m = make ~others:[ attacker ~kind:Companion () ] quiet in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  assert_that (only_batch m) (one_stick_held (0., 1.) ~ms:run_ms)

(* The camera looks where the player comes from: one that follows there is no
   reason to turn, and what is on the way is not in the picture. *)
let backward_never_turns _ =
  let from : World.vec = { x = 0.1; y = 1.5 } in
  let m = make ~others:[ attacker ~from ~speed:1.1 () ] quiet in
  ends_ok m ~wild:Flee_and_go [ move 0. (-1.) 6_000 ];
  assert_that (only_batch m) (one_stick_held (0., -1.) ~ms:6_000)

(* {1 What ends a walk} *)

let a_talk_ends_the_walk _ =
  let m = make (fun m -> if m.world.t_ms >= 1_000. then m.talk <- true) in
  ends_ok m ~wild:Abort (forward run_ms);
  let cancelled (at, call) = if call = Wire.Cancel then Some at else None in
  assert_that
    (List.find_map cancelled (List.rev m.calls))
    (is_some_and (all_of [ above 1_290.; below 1_400. ]))

let push mode : Sv_rules.Walk_args.until =
  Dialog_race { mode; stick = (0., 1.) }

(* No stick of the walk's own, then forward to the talk. *)
let push_to_a_talk_dodges _ =
  let m =
    make
      ~others:[ attacker () ]
      (fun m -> if m.world.t_ms >= 7_000. then m.talk <- true)
  in
  ends_ok ~until:(push Directional) m ~wild:Flee_and_go [];
  dodged m;
  (* Two nudges of 0.3 s ask whether the talk holds the player. *)
  assert_that m.world.player.y (below 8.2)

let a_talk_already_open_is_not_pushed_into _ =
  let m = make quiet in
  m.talk <- true;
  ends_ok ~until:(push Directional) m ~wild:Flee_and_go [];
  assert_that (off_the_centre m) is_empty

let a_push_that_meets_no_talk_fails _ =
  let m = make quiet in
  assert_that
    (walk ~until:(push Directional) m ~wild:Flee_and_go [])
    (is_error_and_holds (contains_substring "walk_failed"))

(* A push that also presses A is not the dodge's, which presses none. *)
let a_push_with_a_presses_it _ =
  let m = make (fun m -> if m.world.t_ms >= 3_000. then m.talk <- true) in
  ends_ok ~until:(push Directional_spam_a) m ~wild:Flee_and_go [];
  let presses_a = function
    | Wire.Press { buttons; _ } -> List.mem Wire.A buttons
    | Wait _ -> false
  in
  let sent = function
    | _, Wire.Submit { commands; _ } | _, Cancel_then { commands; _ } ->
        List.exists presses_a commands
    | _ -> false
  in
  assert_that (List.exists sent m.calls) (equal_to true)

let through_a_door ~at m =
  m.gone <- m.world.t_ms >= at && m.world.t_ms < at +. 3_000.

(* The door takes the player before the stick is over. *)
let out_of_a_door _ =
  let m = make (through_a_door ~at:2_575.) in
  ends_ok m ~wild:Flee_and_go [ move 0. (-1.) 3_200 ];
  let runs p = p.at_ms > 3_250. && p.left <> (0., 0.) in
  assert_that (List.filter runs m.played) is_empty

(* A door reached on a detour: the way back is not run in the loading screen. *)
let a_door_on_a_detour _ =
  let m = make ~others:[ attacker () ] (through_a_door ~at:5_500.) in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  assert_that (off_line_most m) (above 0.2);
  assert_that (log_text m)
    (not_ (contains_substring "more to finish the detour"))

(* The picture leaves the overworld 4 s before the scene's dialog, and the
   sticks end in between. *)
let a_scene_after_the_sticks _ =
  let at_ms m ms = m.world.t_ms >= ms && m.world.t_ms < ms +. frame_ms in
  let m =
    make (fun m ->
        if at_ms m 1_500. then m.gone <- true;
        if m.world.t_ms >= 5_500. then m.talk <- true)
  in
  ends_ok m ~wild:Flee_and_go (forward 2_000);
  assert_that m.world.t_ms (all_of [ above 5_700.; below 6_200. ])

(* {1 The camera turned while the walk runs} *)

let pushes =
  [ move ~right:(-0.35, 0.35) 0. 1. 230; move ~right:(-0.35, 0.) 0. 1. 160 ]

(* The camera pushes sent, one after the other. *)
let pushed m =
  let next seen (p : played) =
    if p.right = (0., 0.) || List.nth_opt seen 0 = Some p.right then seen
    else p.right :: seen
  in
  List.rev (List.fold_left next [] (List.rev m.played))

let the_pushes =
  let same (m : Sv_rules.Walk_args.stick_move) =
    pair (float_equal (fst m.right_stick)) (float_equal (snd m.right_stick))
  in
  elements_are (List.map same pushes)

let camera_pushes ~first_ms _ =
  let moves = forward first_ms @ pushes @ forward (run_ms - first_ms) in
  let alone = make quiet and m = make ~others:[ attacker () ] quiet in
  ends_ok alone ~wild:Abort moves;
  ends_ok m ~wild:Abort moves;
  assert_that (pushed alone) the_pushes;
  assert_that (pushed m) the_pushes;
  dodged m;
  assert_that (World.distance m.world.player alone.world.player) (below 0.3);
  assert_that (let_go_ms m) is_empty

(* {1 Battles} *)

let starts_at_a_menu _ =
  let m = make quiet in
  m.menu <- true;
  ends_ok m ~wild:Flee_and_go [ move 0. 0. 300 ];
  assert_that m.menu (equal_to false)

let a_long_opening _ =
  let m = make (opens_a_battle ~opening_ms:7_000. ~at:1_000.) in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  assert_that m.menu (equal_to false)

(* The sticks end in the battle's opening. *)
let a_battle_after_the_sticks _ =
  let m = make (opens_a_battle ~at:1_500.) in
  ends_ok m ~wild:Flee_and_go (forward 2_000);
  assert_that m.menu (equal_to false)

let between from until m = m.world.t_ms >= from && m.world.t_ms < until

let ran_to script =
  let m = make script in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  m.world.player.y

(* Black reads as a teal box that prints. No battle follows it here, so the walk
   goes on as after any picture without the overworld. *)
let a_fade_is_no_dialog _ =
  let fade ~teal m =
    m.gone <- between 1_000. 1_600. m;
    m.teal <- teal && m.gone
  in
  assert_that
    (ran_to (fade ~teal:true))
    (float_equal ~epsilon:0.01 (ran_to (fade ~teal:false)))

(* The overworld is lost for a picture, and a battle opens 2 s later: the walk
   goes on from where the battle opened. *)
let a_gap_before_a_battle_is_forgotten _ =
  let battle = opens_a_battle ~at:3_000. in
  let gap m =
    if m.world.t_ms < 2_900. then m.gone <- between 1_000. 1_010. m;
    battle m
  in
  assert_that (ran_to gap) (float_equal ~epsilon:0.3 (ran_to battle))

(* A dialog holds the player from its first picture on, so what was sent since is
   sent again. The meadow's player ran on for the 0.3 s a dialog must stay and
   until the next sticks: that much further it ends. *)
let a_dialog_that_goes_is_counted_from_its_start _ =
  let passing m = m.talk <- between 2_000. 2_330. m in
  let further = ran_to passing -. ran_to quiet in
  assert_that further (all_of [ above 0.65; below 0.9 ])

let after_a_flee _ =
  let far = attacker ~from:{ x = 0.1; y = 5. } () in
  let m = make ~others:[ far ] (opens_a_battle ~at:1_000.) in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  assert_that m.menu (equal_to false);
  passed_and_back m

(* {1 The camera's tilt, which the walk counts} *)

(* With another tilt it seems to stand in the walk's way, or near it. *)
let beside_the_way () = attacker ~from:{ x = 1.; y = 5. } ~speed:0. ()
let kept_to_its_line m = assert_that (off_line_most m) (below 0.1)

let camera_pushed_up _ =
  let m = make ~others:[ beside_the_way () ] quiet in
  let up = move ~right:(0., 1.) 0. 1. 150 in
  ends_ok m ~wild:Flee_and_go (forward 300 @ (up :: forward run_ms));
  assert_that m.world.camera.tilt (below 10.);
  kept_to_its_line m

(* The game sets the camera level, which before looked down as in most walks. *)
let level_after_a_flee _ =
  let battle = opens_a_battle ~at:1_000. in
  let levelled m =
    battle m;
    if m.menu then m.world.camera <- { m.world.camera with tilt = 15. }
  in
  let m = make ~others:[ beside_the_way () ] levelled in
  ends_ok m ~wild:Flee_and_go (forward run_ms);
  assert_that m.menu (equal_to false);
  kept_to_its_line m

let () =
  run_test_tt_main
    ("walks dodge"
    >::: [
           "flee_and_go: round it and back" >:: goes_round_and_back Flee_and_go;
           "with the camera pushed up" >:: camera_pushed_up;
           "with the camera level after a flee" >:: level_after_a_flee;
           "flee: round it and back" >:: goes_round_and_back Flee;
           "abort: round it and back" >:: goes_round_and_back Abort;
           "companions change nothing" >:: companions_change_nothing;
           "backward: no turn for one in the picture" >:: backward_never_turns;
           "a talk that stays ends the walk" >:: a_talk_ends_the_walk;
           "the push to a talk dodges" >:: push_to_a_talk_dodges;
           "no push into a talk already open"
           >:: a_talk_already_open_is_not_pushed_into;
           "a push that meets no talk fails" >:: a_push_that_meets_no_talk_fails;
           "a push with A presses it" >:: a_push_with_a_presses_it;
           "backward out of a door: nothing more" >:: out_of_a_door;
           "a door on a detour ends the walk" >:: a_door_on_a_detour;
           "a scene opens before its dialog" >:: a_scene_after_the_sticks;
           "camera pushes before a dodge" >:: camera_pushes ~first_ms:300;
           "camera pushes during a dodge" >:: camera_pushes ~first_ms:1_500;
           "flee_and_go from a battle's menu" >:: starts_at_a_menu;
           "a battle that opens slowly is fled" >:: a_long_opening;
           "a battle after the sticks is fled" >:: a_battle_after_the_sticks;
           "a fade is no dialog" >:: a_fade_is_no_dialog;
           "a gap before a battle is forgotten"
           >:: a_gap_before_a_battle_is_forgotten;
           "a dialog that goes is counted from its start"
           >:: a_dialog_that_goes_is_counted_from_its_start;
           "the walk going on after a flee dodges" >:: after_a_flee;
         ])
