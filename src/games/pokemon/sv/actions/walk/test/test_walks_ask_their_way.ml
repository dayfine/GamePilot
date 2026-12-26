(* A walk that asks its way as it runs, played through the live race on a
   scripted daemon ({!Scripted_meadow}). The sources are made up: each tells the
   walk to run on ahead, and they differ in when and whether they answer. *)

open OUnit2
open Matchers
open Scripted_meadow

(* The plan of a walk that asks its way has lowered the camera. *)
let make ?others ?rock = make ?others ?rock ~tilt:Sv_walk.Counted_tilt.lowered

module Source = Sv_walk.Way_source

let ahead hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let above = gt (module Float_ord)
let below = lt (module Float_ord)
let never_let_go m = assert_that (let_go_ms m) is_empty

(* 4 s ahead from every second's picture, told [slow_ms] later; what [instead]
   gives for a picture is told in its place. *)
let straight_on ?(slow_ms = 0.) ?(instead = fun _ -> None) () : Source.t =
  let last_ms = ref Float.neg_infinity in
  fun asked ->
    match instead asked with
    | Some answer -> answer
    | None when asked.t_ms -. !last_ms < 1_000. +. slow_ms -> Nothing_new
    | None ->
        last_ms := asked.t_ms -. slow_ms;
        let start_ms = asked.t_ms +. 100. in
        let worked_out : Sv_walk.Stretch_start.worked_out =
          { asked_ms = !last_ms; start_ms }
        in
        Run { moves = [ ahead 4_000 ]; worked_out }

let talk_at ms m = if m.t_ms >= ms then m.talk <- true
let first = [ ahead 1_500 ]
let ends_ok m source = assert_that (asks_its_way m source first) is_ok

let fails m source why =
  assert_that (asks_its_way m source first) (is_error_and_holds (equal_to why))

(* The sticks go on for a moment to ask whether the talk holds the player. *)
let run_until_a_talk source =
  let m = make (talk_at 20_000.) in
  ends_ok m source;
  never_let_go m;
  assert_that m.player.north (all_of [ above 19.9; below 21.5 ])

let runs_until_a_talk _ = run_until_a_talk (straight_on ())

let runs_on_while_a_slow_source_thinks _ =
  run_until_a_talk (straight_on ~slow_ms:400. ())

let unknown ~from_ms ~to_ms (asked : Source.asked) =
  if asked.t_ms >= from_ms && asked.t_ms < to_ms then
    Some (Source.Unknown "no edge")
  else None

let runs_on_while_no_way_is_known _ =
  run_until_a_talk
    (straight_on ~instead:(unknown ~from_ms:5_000. ~to_ms:7_500.) ())

(* The last stretch is over about 4 s after the last answer. *)
let stands_and_goes_on_when_it_is_known_again _ =
  let m = make (talk_at 20_000.) in
  ends_ok m (straight_on ~instead:(unknown ~from_ms:5_000. ~to_ms:12_000.) ());
  let let_go = let_go_ms m in
  assert_that (List.hd let_go) (all_of [ above 7_900.; below 9_500. ]);
  assert_that (List.hd (List.rev let_go)) (below 12_400.)

let no_way_for_a_minute _ =
  let m = make ignore in
  fails m
    (straight_on ~instead:(unknown ~from_ms:0. ~to_ms:infinity) ())
    "no_way";
  assert_that m.player.north (float_equal ~epsilon:0.1 1.5)

let the_source_gives_up _ =
  let instead (asked : Source.asked) =
    if asked.t_ms > 6_000. then Some (Source.Give_up "no edge for 3 s")
    else None
  in
  let m = make ignore in
  fails m (straight_on ~instead ()) "way_lost";
  assert_that m.player.north (float_equal ~epsilon:0.2 6.)

(* {1 What interrupts it} *)

let battles_seen source =
  let most = ref 0 in
  ( (fun (asked : Source.asked) ->
      most := max !most asked.battles;
      source asked),
    fun () -> !most )

(* The source tells no way for a while after: it runs all the same. *)
let after_a_battle_it_runs_at_once _ =
  let instead (asked : Source.asked) =
    if asked.battles = 1 then unknown ~from_ms:0. ~to_ms:12_000. asked else None
  in
  let source, battles = battles_seen (straight_on ~instead ()) in
  let m =
    make (fun m ->
        opens_a_battle ~at:5_000. m;
        talk_at 20_000. m)
  in
  ends_ok m source;
  assert_that (battles ()) (equal_to 1);
  let runs p = p.at_ms > 9_900. && snd p.left > 0.9 in
  let went_on = List.find_opt runs (List.rev m.played) in
  assert_that
    (Option.map (fun p -> p.at_ms) went_on)
    (is_some_and (below 11_000.));
  assert_that m.player.north (above 13.5)

(* To the left, off what stands ahead of where the flee sets the player down. *)
let after_a_battle_it_runs_the_way_told _ =
  let told = ref false in
  let instead (asked : Source.asked) =
    if asked.battles = 0 || !told then None
    else (
      told := true;
      let worked_out : Sv_walk.Stretch_start.worked_out =
        { asked_ms = asked.t_ms; start_ms = asked.t_ms +. 350. }
      in
      let left = { (ahead 2_000) with x = -1.; y = 0. } in
      Some (Source.Run { moves = [ left ]; worked_out }))
  in
  let m =
    make (fun m ->
        opens_a_battle ~at:5_000. m;
        talk_at 20_000. m)
  in
  ends_ok m (straight_on ~instead ());
  let runs p =
    p.at_ms > 9_900. && Float.hypot (fst p.left) (snd p.left) > 0.9
  in
  assert_that
    (List.find_opt runs (List.rev m.played))
    (is_some_and (field (fun p -> fst p.left) (below (-0.9))))

(* While the menu shows, before the flee: from then on no time is lost. *)
let in_a_battle_it_gets_the_way_after_it _ =
  let m =
    make (fun m ->
        opens_a_battle ~at:5_000. m;
        talk_at 20_000. m)
  in
  let on_the_menu = ref [] and straight = straight_on () in
  let source (asked : Source.asked) : Source.answer =
    if asked.in_battle then (
      on_the_menu := (m.menu, asked.battles) :: !on_the_menu;
      Nothing_new)
    else straight asked
  in
  ends_ok m source;
  assert_that (List.mem (true, 0) !on_the_menu) (equal_to true)

let attacker =
  {
    from = { north = 4.; east = 0.1 };
    speed = 0.3;
    wakes_ms = 1_500.;
    companion = false;
  }

(* A stretch asked for after the dodge leads on from where that left it. *)
let dodges_under_changing_stretches _ =
  let m = make ~others:[ attacker ] (talk_at 12_000.) in
  ends_ok m (straight_on ~slow_ms:300. ());
  never_let_go m;
  assert_that m.nearest (above 0.15);
  assert_that m.player.north (above 10.);
  let straight p = p.left = (0., 1.) in
  assert_that
    (List.for_all straight (List.filter (fun p -> p.at_ms > 9_000.) m.played))
    (equal_to true)

(* The one stretch was worked out before the dodge began, and is taken in the
   middle of it: the walk comes back to where it leads, not to beside it. *)
let a_stretch_from_before_the_dodge _ =
  let m = make ~others:[ attacker ] (talk_at 10_500.) in
  let turned_at_the_swap = ref false in
  let source (asked : Source.asked) : Source.answer =
    if asked.t_ms <> 2_900. then Nothing_new
    else (
      turned_at_the_swap := Float.abs m.player.east > 0.05;
      let worked_out : Sv_walk.Stretch_start.worked_out =
        { asked_ms = 1_500.; start_ms = 2_950. }
      in
      Run { moves = [ ahead 7_500 ]; worked_out })
  in
  assert_that (asks_its_way m source [ ahead 4_000 ]) is_ok;
  assert_that !turned_at_the_swap (equal_to true);
  assert_that m.nearest (above 0.15);
  assert_that m.player.east (float_equal ~epsilon:0.2 0.)

let boulder = { near = 3.; far = 3.8; left = -0.5; right = 0.5 }

let turns_from_a_rock _ =
  let m = make ~rock:boulder (talk_at 14_000.) in
  ends_ok m (straight_on ());
  never_let_go m;
  assert_that m.player.north (above (boulder.far +. 2.))

(* {1 The story scene at its end} *)

let gone_from ms m = if m.t_ms >= ms then m.gone <- true

let a_scene_ends_it _ =
  let m =
    make (fun m ->
        gone_from 6_000. m;
        talk_at 9_000. m)
  in
  ends_ok m (straight_on ())

let a_screen_nobody_knows _ =
  fails (make (gone_from 6_000.)) (straight_on ()) "unknown_screen"

let () =
  run_test_tt_main
    ("walks ask their way"
    >::: [
           "runs until a talk" >:: runs_until_a_talk;
           "runs on while a slow source thinks"
           >:: runs_on_while_a_slow_source_thinks;
           "runs on while no way is known" >:: runs_on_while_no_way_is_known;
           "stands, and goes on when it is known again"
           >:: stands_and_goes_on_when_it_is_known_again;
           "no way for a minute" >:: no_way_for_a_minute;
           "the source gives up" >:: the_source_gives_up;
           "after a battle it runs at once" >:: after_a_battle_it_runs_at_once;
           "after a battle, the way told"
           >:: after_a_battle_it_runs_the_way_told;
           "in a battle, the way after it"
           >:: in_a_battle_it_gets_the_way_after_it;
           "dodges under changing stretches" >:: dodges_under_changing_stretches;
           "a stretch from before the dodge" >:: a_stretch_from_before_the_dodge;
           "turns from a rock" >:: turns_from_a_rock;
           "a scene ends it" >:: a_scene_ends_it;
           "a screen nobody knows" >:: a_screen_nobody_knows;
         ])
