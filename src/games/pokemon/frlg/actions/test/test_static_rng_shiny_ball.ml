(* The static_rng plan's ["shiny_ball_row": "cal"]: the shiny's catch throws
   the cal_ball_row ball (a roamer's Master Ball), and the catch it builds. *)

open OUnit2
open Matchers
open Frlg_actions
module CS = Pokemon_catch.Catch_state

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let fallback : Wild_rng_plan.trainer_ids = { tid = Some 1; sid = Some 2 }
let row_1 = Run_options.set Run_options.none "cal_ball_row" "1"

let decode ?(options = Run_options.none) json =
  Static_rng.decode ~options ~fallback (obj json)
  |> Result.map (fun (p : Static_rng.plan) -> p.shiny_ball_row)
  |> Result.map_error Pokemon_engine.Failure.cause_to_string

let show_row = [%show: (int option, string) result]

let cal_takes_option_row _ =
  assert_that
    (decode ~options:row_1 {|{"species": "raikou", "shiny_ball_row": "cal"}|})
    (equal_to ~printer:show_row (Ok (Some 1)))

let cal_takes_plan_row _ =
  assert_that
    (decode
       {|{"species": "raikou", "shiny_ball_row": "cal", "cal_ball_row": 3}|})
    (equal_to ~printer:show_row (Ok (Some 3)))

let cal_without_row _ =
  assert_that
    (decode {|{"species": "raikou", "shiny_ball_row": "cal"}|})
    (equal_to ~printer:show_row (Ok None))

let absent_is_none _ =
  assert_that
    (decode ~options:row_1 {|{"species": "raikou"}|})
    (equal_to ~printer:show_row (Ok None))

let other_word_refused _ =
  assert_that
    (Result.is_error
       (decode {|{"species": "raikou", "shiny_ball_row": "top"}|}))
    (equal_to ~printer:string_of_bool true)

let park_and_catch_refused _ =
  assert_that
    (Result.is_error
       (decode
          {|{"species": "raikou", "shiny_ball_row": "cal",
             "park_on_shiny": true}|}))
    (equal_to ~printer:string_of_bool true)

let row_catch () =
  let capture =
    Result.get_ok
      (Capture_plan.read ~where:""
         (obj {|{"species": "raikou", "ball": "ultra-ball", "balls": 1}|}))
  in
  Rng_calibrated_steps.ball_row_catch ~ball_row:1
    (Wild_rng_plan.default_catch_config, Wild_rng_plan.throw_only_policy capture)

let row_catch_bag_row _ =
  let config, _ = row_catch () in
  assert_that
    (config.Battle_catch_steps.ball = On_row { row = 1; master_ok = false })
    (equal_to ~printer:string_of_bool true)

let row_catch_master_named _ =
  let config, policy = row_catch () in
  let config, _ =
    Rng_calibrated_steps.ball_row_catch ~ball_row:0
      (config, { policy with CS.ball_name = "master-ball" })
  in
  assert_that
    (config.Battle_catch_steps.ball = On_row { row = 0; master_ok = true })
    (equal_to ~printer:string_of_bool true)

let row_catch_ball_name _ =
  let _, policy = row_catch () in
  assert_that policy.CS.ball_name (equal_to ~printer:Fun.id "row 1's ball")

let row_catch_keeps_budget _ =
  let _, policy = row_catch () in
  assert_that policy.CS.max_balls (equal_to ~printer:string_of_int 1)

let () =
  run_test_tt_main
    ("static_rng shiny_ball_row"
    >::: [
           "cal takes --options cal_ball_row" >:: cal_takes_option_row;
           "cal takes the plan's cal_ball_row" >:: cal_takes_plan_row;
           "absent: the plan's ball" >:: absent_is_none;
           "a word other than cal is refused" >:: other_word_refused;
           "park_on_shiny with it is refused" >:: park_and_catch_refused;
           "row catch: bag row" >:: row_catch_bag_row;
           "cal with no row: the plan's ball" >:: cal_without_row;
           "row catch: a Master Ball only when the plan names it"
           >:: row_catch_master_named;
           "row catch: ball named by row" >:: row_catch_ball_name;
           "row catch: ball budget kept" >:: row_catch_keeps_budget;
         ])
