(* The miss search and the offset estimate against three Latios calibration
   battles on console A (2026-11-29, static-rng-testing-15/16/17): each run's
   confirmed seed, the table it logged and, for 15 and 16, the advance a human
   read off the caught Latios's Summary (580 aimed, 581 hit; 471 aimed, 471
   hit). *)

open OUnit2
open Matchers
open Bdsp_rng

(* Re-declared so [ppx_deriving] derives [show_verdict], the printer for a
   mismatch. *)
type verdict = Static_miss_search.verdict =
  | Hit of int
  | Ambiguous of int list
  | No_match
[@@deriving show]

type run = int * int [@@deriving show]
type estimate = int option [@@deriving show]

let latios =
  List.find (fun (t : Static_targets.t) -> t.id = "latios") Static_targets.all

let searcher (s0, s1, s2, s3) =
  Static_encounter.searcher
    { Xorshift128.s0; s1; s2; s3 }
    latios.template ~tsv:0 ~synchronize_nature:None

let testing_15 = searcher (0xba5113e7, 0x60a3d8fe, 0x5d44de2c, 0x8855e4b6)
let testing_16 = searcher (0x8dc2dcc2, 0xe3908cc4, 0x343dfdcf, 0xb911b85d)
let testing_17 = searcher (0x57d0865b, 0xbf272639, 0xcc8a34e4, 0xfc534eaf)
let level = latios.template.level
let base_stats = latios.base_stats
let radius = 10

(* Stats only, as the Summary reader gives them: no nature, gender or star. *)
let reading (hp, attack, defense, spatk, spdef, speed) :
    Rng_calibration.observed =
  {
    nature = None;
    gender = None;
    shiny = None;
    stats =
      {
        hp = Some hp;
        attack = Some attack;
        defense = Some defense;
        spatk = Some spatk;
        spdef = Some spdef;
        speed = Some speed;
      };
    base_stats;
    level;
  }

let verdict_case name searcher ~aimed stats expected =
  name >:: fun _ ->
  assert_that
    (Static_miss_search.verdict searcher ~aimed ~radius (reading stats))
    (equal_to ~printer:show_verdict expected)

let verdict_tests =
  [
    verdict_case "testing-15: Modest 213/133/138/228/175/166 is +1" testing_15
      ~aimed:580
      (213, 133, 138, 228, 175, 166)
      (Hit 1);
    verdict_case "testing-15: the aimed Bashful also shows at 579" testing_15
      ~aimed:580
      (213, 149, 138, 204, 180, 175)
      (Ambiguous [ -1; 0 ]);
    verdict_case "testing-16: Adamant 206/144/135/187/180/180 is +0" testing_16
      ~aimed:471
      (206, 144, 135, 187, 180, 180)
      (Hit 0);
    verdict_case "a reading nothing nearby gives" testing_16 ~aimed:471
      (1, 2, 3, 4, 5, 6) No_match;
  ]

let format_case name verdict expected =
  name >:: fun _ ->
  assert_that
    (Static_miss_search.verdict_to_string ~aimed:580 verdict)
    (equal_to ~printer:Fun.id expected)

let format_tests =
  [
    format_case "a hit" (Hit 1) "aimed 580, got 581 (+1)";
    format_case "a run"
      (Ambiguous [ -1; 0 ])
      "aimed 580, got 579 or 580 (-1..+0)";
    format_case "no match" No_match
      "aimed 580, no advance within the search fits";
  ]

let run_case name searcher advance expected =
  name >:: fun _ ->
  assert_that
    (Static_miss_search.alike_run searcher ~base_stats ~level ~radius advance)
    (equal_to ~printer:show_run expected)

let distinct_case name searcher advance expected =
  name >:: fun _ ->
  assert_that
    (Static_miss_search.distinct searcher ~base_stats ~level ~radius advance)
    (equal_to ~printer:string_of_bool expected)

let run_tests =
  [
    run_case "testing-17: 550-553 log the same Docile" testing_17 551 (550, 553);
    run_case "testing-17: 558-560 log the same Lonely" testing_17 560 (558, 560);
    run_case "testing-15: 581 stands alone" testing_15 581 (581, 581);
    distinct_case "testing-15: 581 is distinct" testing_15 581 true;
    distinct_case "testing-15: 580 is not" testing_15 580 false;
  ]

(* A run shares IVs and nature but not EC or PID: shininess is per advance. *)
let pid_test =
  "testing-17: 550-553 differ in EC and PID" >:: fun _ ->
  let at = Static_encounter.generate_at testing_17 in
  List.iter
    (fun advance ->
      let (a : Static_encounter.pokemon) = at advance
      and (b : Static_encounter.pokemon) = at (advance + 1) in
      assert_that
        (a.ivs = b.ivs && a.nature = b.nature)
        (equal_to ~printer:string_of_bool true);
      assert_that
        (a.pid <> b.pid && a.ec <> b.ec)
        (equal_to ~printer:string_of_bool true))
    [ 550; 551; 552 ]

let record_all misses =
  List.fold_left
    (fun t (used_offset, miss) ->
      Static_offset_estimate.record t ~used_offset ~miss)
    Static_offset_estimate.empty misses

let estimate_case name misses expected =
  name >:: fun _ ->
  assert_that
    (Static_offset_estimate.estimate (record_all misses))
    (equal_to ~printer:show_estimate expected)

let long_history = List.init 15 (fun i -> (0, if i < 5 then 5 else -1))

let estimate_tests =
  [
    estimate_case "no catch, no estimate" [] None;
    estimate_case "580 -> 581 and 471 -> 471 at offset 0"
      [ (0, 1); (0, 0) ]
      (Some 0);
    estimate_case "a later +1 catch at offset +1 implies +2"
      [ (0, 1); (0, 0); (1, 1) ]
      (Some 1);
    estimate_case "a misread beyond the table is dropped"
      [ (0, 1); (0, 40) ]
      (Some 1);
    estimate_case "only the last ten count" long_history (Some (-1));
    ( "history is capped" >:: fun _ ->
      assert_that
        (List.length
           (Static_offset_estimate.implied_offsets (record_all long_history)))
        (equal_to ~printer:string_of_int Static_offset_estimate.max_history) );
  ]

let () =
  run_test_tt_main
    ("static_miss_search"
    >::: verdict_tests @ format_tests @ run_tests @ (pid_test :: estimate_tests)
    )
