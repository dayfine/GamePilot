(* A wild RNG miss on the Switch: which foes the calibration catch takes
   (Wild_calibration_catch: catch rate 50 and up), and an uncaught miss
   setting its target aside so the next attempt times another
   (Rng_calibrated_steps). *)

open OUnit2
open Matchers
open Frlg_actions

let caught species =
  Option.is_some
    (Wild_calibration_catch.policy ~log:ignore ~ball:"ultra-ball"
       ~species:(fun () -> Some species))

let bool = equal_to ~printer:string_of_bool

let catch_cases =
  [
    ( "fearow (90) is caught" >:: fun _ ->
      assert_that (caught "fearow") (bool true) );
    ( "persian (90) is caught" >:: fun _ ->
      assert_that (caught "persian") (bool true) );
    ( "marowak (75) is caught" >:: fun _ ->
      assert_that (caught "marowak") (bool true) );
    ( "onix (45) is left uncaught" >:: fun _ ->
      assert_that (caught "onix") (bool false) );
    ( "gyarados (45) is left uncaught" >:: fun _ ->
      assert_that (caught "gyarados") (bool false) );
  ]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let no_waits : Frlg_rng.Rng_timings.t =
  {
    seed_delay_ms = 0;
    csf_delay_ms = 0;
    recap_delay_ms = 0;
    teachy_delay_ms = 0;
    ingame_delay_ms = 0;
  }

let target seed advance : Rng_calibrated_steps.rng_target =
  {
    seed;
    table_delay_ms = 0;
    advance;
    timings = no_waits;
    description = Printf.sprintf "%04X / %d" seed advance;
    adapt_policy = Fun.id;
  }

let first_target = target 0x1E44 1705

(* A Switch spec whose misses are all left uncaught; [find_target] keeps the
   exclusions each later attempt is timed with. *)
let uncaught_spec ~seen_exclusions : Rng_calibrated_steps.spec =
  let capture =
    Result.get_ok
      (Capture_plan.read ~where:""
         (obj {|{"species": "onix", "ball": "ultra-ball", "balls": 10}|}))
  in
  {
    prefix = "Wild RNG";
    is_switch = true;
    total_attempts = 5;
    cal_ball_row = 0;
    capture;
    catch_mode = Throw_only;
    visual_shiny_check = true;
    initial_boot_offset_ms = 0;
    initial_ingame_offset = 0;
    calibration_catch = (fun ~species:_ -> None);
    initial_target = first_target;
    find_target =
      (fun ~boot_offset_ms:_ ~ingame_offset:_ ~csf_offset:_ ~exclude_targets ->
        seen_exclusions := exclude_targets;
        Ok (target 0x2A01 900));
    find_encounter = (fun _ () -> false);
    reset_mode = Mgba;
    calibrate_miss =
      (fun ~label:_
        ~slot:_
        ~target:_
        ~calibrator
        ~used_boot_offset_ms:_
        ~used_ingame_offset:_
        ~used_csf_offset:_
        _
      -> (calibrator, None));
  }

(* Attempt 1 at [first_target], its miss left uncaught, then attempt 2: the
   targets attempt 2 is timed without, and the targets [on_exclude] was told. *)
let uncaught_miss () =
  let seen_exclusions = ref [] and told = ref [] in
  let steps =
    Rng_calibrated_steps.make ~log:ignore
      ~on_exclude:(fun t -> told := t :: !told)
      (uncaught_spec ~seen_exclusions)
  in
  let catch = Option.get steps.policy_catch in
  ignore (catch.find_encounter () : bool);
  catch.on_miss ~party:1;
  ignore (catch.find_encounter () : bool);
  (!seen_exclusions, !told)

let pairs =
  equal_to ~printer:(fun l ->
      String.concat ";"
        (List.map (fun (s, a) -> Printf.sprintf "%04X/%d" s a) l))

let uncaught_cases =
  [
    ( "an uncaught miss's target is excluded from the next attempt" >:: fun _ ->
      assert_that (fst (uncaught_miss ())) (pairs [ (0x1E44, 1705) ]) );
    ( "an uncaught miss tells on_exclude its target" >:: fun _ ->
      assert_that (snd (uncaught_miss ())) (pairs [ (0x1E44, 1705) ]) );
  ]

let () =
  run_test_tt_main ("wild miss calibration" >::: catch_cases @ uncaught_cases)
