(* The attempts run option of the RNG hunt programs: checked against each
   program's declaration, as a run's options are, then read by the hunt of the
   program's own plan (found with Repo_io.Repo_files). The tries show in the
   hunt's time limit, which is worked out from them. *)

open OUnit2
open Matchers
module Plan = Pokemon_engine.Plan

let checked program attempts =
  Program_registry.check_options
    (Program_registry.find program)
    [ ("attempts", attempts) ]

let plan_dir name =
  let program = Option.get (Program_registry.find ("frlg." ^ name)) in
  Option.get program.checkpoints |> Repo_io.Repo_files.require |> Result.get_ok

let limit options ~program ~checkpoint ~hunt =
  let plan_dir = plan_dir program in
  Result.map
    (fun (plan : Plan.t) ->
      List.find_opt (fun (e : Plan.event) -> e.id = hunt) plan.checkpoint.events
      |> Fun.flip Option.bind (fun (e : Plan.event) -> e.time_limit_s))
    (Frlg_series.Plan_dir.load_plan ~options ~plan_dir checkpoint)

let printer = function
  | Error e -> "Error " ^ e
  | Ok s -> Option.fold ~none:"no limit" ~some:string_of_int s

(* [seconds]: the hunt's limit at 3 tries. *)
let taken program ~checkpoint ~hunt seconds =
  let id = "frlg." ^ program in
  [
    ( id ^ ": attempts=3 gives its hunt 3 tries" >:: fun _ ->
      assert_that
        (Result.bind (checked id "3") (limit ~program ~checkpoint ~hunt))
        (equal_to ~printer (Ok (Some seconds))) );
    ( id ^ ": attempts=100 is refused" >:: fun _ ->
      assert_that (checked id "100")
        (is_error_and_holds (contains_substring "attempts is 1 to 99")) );
  ]

let () =
  run_test_tt_main
    ("rng_attempts_option"
    >::: List.concat
           [
             taken "wild_rng" ~checkpoint:"02-shiny-ekans" ~hunt:"shiny_ekans"
               1500;
             taken "static_rng" ~checkpoint:"01-static-rng" ~hunt:"static_rng"
               4050;
             taken "gift_rng" ~checkpoint:"01-gift-rng" ~hunt:"gift_rng" 615;
             taken "roaming_rng" ~checkpoint:"01-roaming-rng"
               ~hunt:"roaming_rng" 3600;
           ])
