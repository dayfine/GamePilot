(* Sv_avoid.Held_dodge: one turn held, and when it changes. The rooms of the
   walk's own way and of each turn are made up. *)
open OUnit2
open Matchers
module Held = Sv_avoid.Held_dodge

(* The turn held after pictures of (ms, the own way's room, each turn's);
   [in_sight] is each turn's by the Pokémon read in the picture alone. *)
let held_through ?in_sight ?(in_front = fun _ -> false) pictures =
  let next held (t_ms, own_way, room) =
    let in_sight = Option.value in_sight ~default:room in
    Held.next held ~restarted:0. ~t_ms ~own_way ~room ~in_sight ~in_front
      ~through:None
  in
  List.fold_left next None pictures |> Option.map (fun (t : Held.t) -> t.deg)

let turned want = is_some_and (float_equal want)
let right_only deg = if deg > 0. then 0.2 else -0.2
let left_only deg = if deg < 0. then 0.2 else -0.2
let all_meet_right deg = if deg < 0. then 0.2 else -0.5
let hardly_better_left deg = if deg < 0. then 0.05 else -0.35
let wide_right_only deg = if deg >= 45. then 0.2 else -0.2
let small_right_or_left deg = if deg >= 30. then -0.5 else 0.2
let hardly_too_near deg = if deg = 15. then -0.05 else 0.2
let hardly_better_wide deg = if deg > 15. then -0.15 else -0.2
let clearer_the_wider deg = if deg > 15. then deg /. 100. else -0.2
let clear_but_widest deg = if deg >= 45. then -0.5 else deg /. 100.
let all_but_30 deg = if deg = 30. then -0.2 else 0.2
let only_30 deg = if deg = 30. then 0.2 else -0.2
let wide_right_least_bad deg = if deg >= 45. then -0.2 else -0.5
let left_better_not_clear deg = if deg < 0. then -0.1 else -0.7
let in_way = -0.3
let hardly_clear = 0.05
let clear_way = 0.5
let started = (0., in_way, right_only)

let cases =
  [
    ("none with the own way clear", [ (0., 0., right_only) ], is_none);
    ( "kept through a gap in the reading",
      [ started; (200., clear_way, right_only); (900., in_way, left_only) ],
      turned 15. );
    ( "over once the way is clear a while",
      [ started; (200., clear_way, right_only); (1300., clear_way, right_only) ],
      is_none );
    ( "not over when the way was clear in two short whiles",
      [
        started;
        (200., clear_way, right_only);
        (900., in_way, right_only);
        (1000., clear_way, right_only);
        (1300., clear_way, right_only);
      ],
      turned 15. );
    ( "to a wider turn before a less wide one",
      [ (0., in_way, only_30); (200., in_way, all_but_30) ],
      turned 45. );
    ( "to the turn with the most room when none is clear",
      [ started; (200., in_way, wide_right_least_bad) ],
      turned 45. );
    ( "kept while the way is hardly clear",
      [
        started;
        (200., hardly_clear, right_only);
        (1300., hardly_clear, right_only);
      ],
      turned 15. );
    ( "kept when hardly too near",
      [ started; (200., in_way, hardly_too_near) ],
      turned 15. );
    ( "kept when a wider turn is hardly better",
      [ started; (200., in_way, hardly_better_wide) ],
      turned 15. );
    ( "to the other side when its own is blocked",
      [ started; (200., in_way, all_meet_right) ],
      turned (-15.) );
    ( "on its side when the other is hardly better",
      [ started; (200., in_way, hardly_better_left) ],
      turned 15. );
    ( "on its side when the other is better but not clear",
      [ started; (200., in_way, left_better_not_clear) ],
      turned 15. );
    ( "no wider than it must",
      [ started; (200., in_way, clearer_the_wider) ],
      turned 30. );
    ( "to the smallest of its own side",
      [ (0., in_way, wide_right_only); (200., in_way, clear_but_widest) ],
      turned 15. );
    ( "to a smaller turn of its own side",
      [ (0., in_way, wide_right_only); (200., in_way, small_right_or_left) ],
      turned 15. );
  ]

let case (name, pictures, want) =
  name >:: fun _ -> assert_that (held_through pictures) want

let no_change_of_side_for_one_out_of_sight _ =
  assert_that
    (held_through
       ~in_sight:(fun _ -> clear_way)
       [ started; (200., in_way, all_meet_right) ])
    (turned 15.)

let behind_a_walking_one_when_held _ =
  let wide_right deg = if deg > 15. then 0.2 else -0.2 in
  assert_that
    (held_through
       ~in_front:(fun deg -> deg = 30.)
       [ started; (200., in_way, wide_right) ])
    (turned 45.)

(* Each new line of a bend bends 20 degrees more to the left: the turn that runs
   the old way on would be one of 75 to the right of the last. *)
let never_wider_than_any_turn _ =
  let next held restarted =
    Held.next held ~restarted ~t_ms:0. ~own_way:in_way ~room:right_only
      ~in_sight:right_only
      ~in_front:(fun _ -> false)
      ~through:None
  in
  let bends = [ 0.; -20.; -40.; -60. ] in
  let held = List.fold_left next None bends in
  assert_that
    (Option.map (Held.turn ~restarted:(-60.)) held)
    (is_some_and (float_equal Held.widest))

(* A ledge on the held side, a battle on every other way: the battle. *)
let a_battle_before_a_ledge _ =
  let ledge_left deg = if deg < 0. then -2.1 else -0.5 +. (deg /. 1000.) in
  let next held =
    Held.next held ~restarted:0. ~t_ms:0. ~own_way:in_way
      ~in_front:(fun _ -> false)
      ~through:None
  in
  let held = next None ~room:left_only ~in_sight:left_only in
  let turn = Option.map (Held.turn ~restarted:0.) in
  assert_that (turn held) (is_some_and (lt (module Float_ord) 0.));
  assert_that
    (turn (next held ~room:ledge_left ~in_sight:ledge_left))
    (is_some_and (ge (module Float_ord) 0.))

let first ?(in_front = fun _ -> false) ?through room =
  Held.next None ~restarted:0. ~t_ms:0. ~own_way:in_way ~room ~in_sight:room
    ~in_front ~through
  |> Option.map (fun (t : Held.t) -> (t.deg, t.side))

let is_turn deg side = is_some_and (pair (float_equal deg) (float_equal side))
let clear_all_round _ = 0.2

let the_first_turn _ =
  let more_left deg = if deg < 0. then 0.3 else 0.2 in
  let before_it deg = deg < 0. in
  assert_that (first more_left) (is_turn (-15.) (-15.));
  assert_that (first ~in_front:before_it more_left) (is_turn 15. 15.);
  assert_that (first (fun deg -> 0.3 +. (deg /. 1000.))) (is_turn 15. 15.);
  assert_that (first (fun deg -> -0.2 +. (deg /. 1000.))) (is_turn 45. 45.);
  assert_that (first (fun _ -> -0.4)) is_none

(* Past several: also straight on, with the side it had. *)
let past_several _ =
  let only wanted ~held:_ turns = List.filter (Float.equal wanted) turns in
  assert_that (first ~through:(only 30.) clear_all_round) (is_turn 30. 30.);
  let held = Some { Held.deg = -30.; side = -30.; clear_since = None } in
  let straight_on ~held turns =
    if held = -30. then only 0. ~held turns else []
  in
  assert_that
    (Held.next held ~restarted:0. ~t_ms:0. ~own_way:in_way ~room:clear_all_round
       ~in_sight:clear_all_round
       ~in_front:(fun _ -> false)
       ~through:(Some straight_on)
    |> Option.map (fun (t : Held.t) -> (t.deg, t.side)))
    (is_turn 0. (-30.))

(* Straight on between two at first, then one of them is left. *)
let straight_on_has_no_side_yet _ =
  let after room =
    let straight = Some { Held.deg = 0.; side = 0.; clear_since = None } in
    Held.next straight ~restarted:0. ~t_ms:0. ~own_way:in_way ~room
      ~in_sight:room
      ~in_front:(fun _ -> false)
      ~through:None
    |> Option.map (fun (t : Held.t) -> (t.deg, t.side))
  in
  assert_that (after left_only) (is_turn (-15.) (-15.));
  assert_that (after right_only) (is_turn 15. 15.);
  assert_that (after clear_all_round) (is_turn 0. 0.);
  assert_that (after (fun _ -> -0.4)) (is_turn 0. 0.)

(* Its order is taken over a held turn that is clear, and none ends the dodge. *)
let the_order_past_several_decides _ =
  let after order =
    Held.next
      (Some { Held.deg = 15.; side = 15.; clear_since = None })
      ~restarted:0. ~t_ms:0. ~own_way:in_way ~room:clear_all_round
      ~in_sight:clear_all_round
      ~in_front:(fun _ -> false)
      ~through:(Some (fun ~held:_ _ -> order))
    |> Option.map (fun (t : Held.t) -> (t.deg, t.side))
  in
  assert_that (after [ -45.; 15. ]) (is_turn (-45.) (-45.));
  assert_that (after []) is_none

let () =
  run_test_tt_main
    ("Sv_avoid.Held_dodge"
    >::: [
           "held" >::: List.map case cases;
           "no change of side for one out of sight"
           >:: no_change_of_side_for_one_out_of_sight;
           "a battle before a ledge" >:: a_battle_before_a_ledge;
           "the first turn" >:: the_first_turn;
           "past several" >:: past_several;
           "the order past several" >:: the_order_past_several_decides;
           "no side yet" >:: straight_on_has_no_side_yet;
           "behind a walking one" >:: behind_a_walking_one_when_held;
           "never wider than any turn" >:: never_wider_than_any_turn;
         ])
