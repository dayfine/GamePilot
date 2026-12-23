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

let pair advance : EM.hit =
  let st advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any in
  let held = st advance and pickup = st 2500 in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny = Normal;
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
  name >:: fun _ -> assert_that (named eggs) (equal_to want)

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

let () = run_test_tt_main ("egg_held_evidence" >::: lead_tests @ reading_tests)
