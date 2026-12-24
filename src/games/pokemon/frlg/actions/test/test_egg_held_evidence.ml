(* The pickup's eggs weighed against an unverified save's held frame: what a
   reading and its Rare Candies leave, and the lead that names another frame. *)

open OUnit2
open Matchers
open Frlg_actions
module E = Egg_held_evidence
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search

let seed = 0x2EC0
let aim = 602
let held : Frlg_rng.Rng_calibration_history.state = { seed; advance = aim }

let pair ?(shiny = Frlg_rng.Pokemon_generation.Star) advance : EM.hit =
  let st advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any in
  let held = st advance and pickup = st 2500 in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny;
  }

let reading level : MS.observation =
  { nature = None; gender = Unknown; level; stats = None }

(* One egg: the held advances its Lv5 reading fits, then each candy's. *)
let add t levels =
  let pairs (obs : MS.observation) =
    List.map pair (List.nth levels (obs.level - 5))
  in
  let search : Egg_calibration_refine.search =
    { pairs; indistinguishable = (fun _ -> false) }
  in
  E.add ~log:ignore search (List.mapi (fun i _ -> reading (5 + i)) levels) t

(* What the eggs say, each with one reading. *)
let named eggs =
  let t = List.fold_left (fun t egg -> add t [ egg ]) (E.start ~held) eggs in
  Option.map
    (fun (s : Frlg_rng.Rng_calibration_history.state) -> s.advance)
    (E.saved_elsewhere t)

let says name eggs want =
  name >:: fun _ ->
  assert_that (named eggs)
    (equal_to ~printer:(Option.fold ~none:"none" ~some:string_of_int) want)

let lead_tests =
  [
    says "no eggs" [] None;
    says "one egg that fits only another frame is chance" [ [ 599 ] ] None;
    says "two are not enough" [ [ 599 ]; [ 599 ] ] None;
    says "three name the frame" [ [ 599 ]; [ 599 ]; [ 599 ] ] (Some 599);
    says "three on three frames name none" [ [ 593 ]; [ 599 ]; [ 605 ] ] None;
    says "eggs that fit both say nothing"
      [ [ 599; 602 ]; [ 599; 602 ]; [ 599; 602 ]; [ 599; 602 ] ]
      None;
    says "eggs that fit nothing say nothing" [ []; []; []; [] ] None;
    says "an egg on the aim alone takes one back"
      [ [ 599 ]; [ 602 ]; [ 599 ]; [ 599 ] ]
      None;
    says "and one more gives it again"
      [ [ 599 ]; [ 602 ]; [ 599 ]; [ 599 ]; [ 599 ] ]
      (Some 599);
    says "two frames level at the front name none"
      [ [ 595; 599 ]; [ 595; 599 ]; [ 595; 599 ] ]
      None;
    says "the one that also fits the next egg is named"
      [ [ 595; 599 ]; [ 595; 599 ]; [ 595; 599 ]; [ 599; 610 ] ]
      (Some 599);
  ]

(* As [named], the last egg plain on the aim's shiny pickup. *)
let named_after_plain_hit eggs =
  let t = List.fold_left (fun t egg -> add t [ egg ]) (E.start ~held) eggs in
  (match E.plain_hit t with
  | Aim_ruled_out t -> E.saved_elsewhere t
  | Unproven | Only_aim_fits -> None)
  |> Option.map (fun (s : Frlg_rng.Rng_calibration_history.state) -> s.advance)

let plain_hit name eggs want =
  name >:: fun _ ->
  assert_that
    (named_after_plain_hit eggs)
    (equal_to ~printer:(Option.fold ~none:"none" ~some:string_of_int) want)

let ruled_out_tests =
  [
    plain_hit "a plain hit that fits one other frame names it"
      [ [ 599; 602 ] ]
      (Some 599);
    plain_hit "a plain hit that fits only the aim blames no save" [ [ 602 ] ]
      None;
    plain_hit "two other frames level name none" [ [ 595; 599; 602 ] ] None;
    plain_hit "an earlier egg settles between them"
      [ [ 599; 602 ]; [ 595; 599; 602 ] ]
      (Some 599);
    plain_hit "earlier eggs cannot name a frame the plain hit does not fit"
      [ [ 599; 602 ]; [ 599; 602 ]; [ 595; 602 ] ]
      None;
    plain_hit "eggs that fit the aim alone outweigh one plain hit"
      [ [ 602 ]; [ 602 ]; [ 602 ]; [ 602 ]; [ 602 ]; [ 595; 602 ] ]
      None;
    plain_hit "as many eggs for the frame as for the aim still name it"
      [ [ 595 ]; [ 602 ]; [ 595; 602 ] ]
      (Some 595);
    ( "after a tie the next egg decides" >:: fun _ ->
      match E.plain_hit (add (E.start ~held) [ [ 595; 599; 602 ] ]) with
      | Aim_ruled_out t ->
          assert_that (E.saved_elsewhere t) is_none;
          assert_that
            (E.saved_elsewhere (add t [ [ 599; 610 ] ]))
            (is_some_and (equal_to { held with advance = 599 }))
      | Unproven | Only_aim_fits -> assert_failure "the aim is not ruled out" );
  ]

(* The verdict on one egg that fits another frame and, on the aim, pickups with
   these shinies. *)
let verdict on_aim =
  let pairs = pair 599 :: List.map (fun shiny -> pair ~shiny aim) on_aim in
  let search : Egg_calibration_refine.search =
    { pairs = (fun _ -> pairs); indistinguishable = (fun _ -> false) }
  in
  match
    E.plain_hit (E.add ~log:ignore search [ reading 5 ] (E.start ~held))
  with
  | Unproven -> "unproven"
  | Only_aim_fits -> "only the aim fits"
  | Aim_ruled_out _ -> "aim ruled out"

let judged name on_aim want =
  name >:: fun _ -> assert_that (verdict on_aim) (equal_to ~printer:Fun.id want)

let verdict_tests =
  [
    judged "shiny pickups alone on the aim rule it out" [ Star; Square ]
      "aim ruled out";
    judged "a pickup beside the shiny one proves nothing" [ Star; Normal ]
      "unproven";
    judged "no pair on the aim proves nothing" [] "unproven";
  ]

let fits_held levels = E.fits_held (add (E.start ~held) levels)

let reading_tests =
  [
    ( "no egg yet: nothing fits" >:: fun _ ->
      assert_that (E.fits_held (E.start ~held)) (equal_to false) );
    ( "a Lv5 reading that fits the aim among others" >:: fun _ ->
      assert_that (fits_held [ [ 599; 602 ] ]) (equal_to true) );
    ( "a candied reading rules the aim out" >:: fun _ ->
      assert_that (fits_held [ [ 599; 602 ]; [ 599 ] ]) (equal_to false) );
    ( "the newest egg is the one asked about" >:: fun _ ->
      let t = add (add (E.start ~held) [ [ 599 ] ]) [ [ 602 ] ] in
      assert_that (E.fits_held t) (equal_to true) );
  ]

let () =
  run_test_tt_main
    ("egg_held_evidence"
    >::: lead_tests @ ruled_out_tests @ verdict_tests @ reading_tests)
