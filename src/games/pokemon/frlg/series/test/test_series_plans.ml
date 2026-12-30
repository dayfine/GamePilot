(* The FRLG series modules that read a program's plan folder (Plan_dir,
   Run_line, Guide_tables, Chain_needs, Console_session), on the repo's own FRLG program plans
   (found with Repo_io.Repo_files.require, as gamepilot run finds them). No
   fakes: nothing here touches a daemon. *)

open OUnit2
open Matchers
open Frlg_series

let programs = "src/games/pokemon/frlg/programs"
let text = equal_to ~printer:Fun.id

let plan_dir program =
  Result.get_ok
    (Repo_io.Repo_files.require (Filename.concat programs (program ^ "/plans")))

let mail_glitch = lazy (plan_dir "glitch/mail_glitch")
let grind = "05-grind-mr-mime"

let capped grind_cap =
  Result.map
    (Run_line.capped_note ~grind_cap)
    (Plan_dir.load_plan ~plan_dir:(Lazy.force mail_glitch) grind)

let promised id = Plan_dir.promised_before ~plan_dir:(Lazy.force mail_glitch) id

(* The plan folders under [dir], by path. *)
let rec plan_folders_in dir =
  Sys.readdir dir |> Array.to_list |> List.sort compare
  |> List.concat_map (fun name ->
         let path = Filename.concat dir name in
         if not (Sys.is_directory path) then []
         else if name = "plans" then [ (path, path) ]
         else plan_folders_in path)

(* Every FRLG program's plan folder, grouped programs among them. *)
let plan_folders () =
  plan_folders_in (Result.get_ok (Repo_io.Repo_files.require programs))

let write_plan dir id json =
  let path = Filename.concat dir (id ^ ".plan.json") in
  Out_channel.with_open_text path (fun oc -> output_string oc json)

let synthetic_daycare_dir ctx =
  let dir = bracket_tmpdir ctx in
  write_plan dir "01-use-parasect"
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "01-use-parasect", "title": "Use Parasect",
         "events": [
           {"id": "swap", "kind": "game_action", "action": "party_swap",
            "args": {"species": "parasect", "target_slot": 1}}]},
       "execution": {"menu": "full"}}|};
  write_plan dir "02-take-parasect"
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "02-take-parasect", "title": "Take Parasect back",
         "events": [
           {"id": "take", "kind": "game_action", "action": "daycare_take",
            "args": {"species": "parasect", "row": 2}}]},
       "execution": {"menu": "full"}}|};
  dir

let goal name met note =
  name >:: fun _ -> assert_that (Run_line.goal_note met) (text note)

let () =
  run_test_tt_main
    ("series_plans"
    >::: [
           ( "load_plan: the plan's own retries, or --retries in their place"
           >:: fun _ ->
             let retries ?retries () =
               Result.map
                 (fun (plan : Pokemon_engine.Plan.t) -> plan.retries)
                 (Plan_dir.load_plan ?retries ~plan_dir:(plan_dir "rng/roaming")
                    "02-roamer-catch")
             in
             let are n = is_ok_and_holds (equal_to ~printer:string_of_int n) in
             assert_that (retries ()) (are 30);
             assert_that (retries ~retries:0 ()) (are 0);
             assert_that (retries ~retries:4 ()) (are 4) );
           goal "goal_note: met" (Some true) " (goal met)";
           goal "goal_note: not met yet" (Some false) " (goal not met yet)";
           goal "goal_note: no goal" None "";
           ( "capped_note: no cap, no note" >:: fun _ ->
             assert_that (capped None) (is_ok_and_holds (text "")) );
           ( "capped_note: a cap with no knows or levels to skip" >:: fun _ ->
             assert_that (capped (Some 8))
               (is_ok_and_holds (text " (grind capped at 8)")) );
           ( "promised_before: the first checkpoint has none before it"
           >:: fun _ ->
             assert_that (promised "01-celadon-setup") (is_ok_and_holds is_none)
           );
           ( "promised_before: a later one reads the one before" >:: fun _ ->
             assert_that (promised grind) (is_ok_and_holds (is_some_and __)) );
           ( "first_start_promise: --party drops the promised party" >:: fun _ ->
             let before =
               Some
                 {
                   Pokemon_engine.Postconditions.none with
                   party = Some (Party_in_order [ "paras" ]);
                 }
             in
             let party b =
               Option.bind b (fun (p : Pokemon_engine.Postconditions.t) ->
                   p.party)
             in
             assert_that
               (party (Plan_dir.first_start_promise ~party:"parasect" before))
               is_none;
             assert_that
               (party (Plan_dir.first_start_promise ~party:"" before))
               (is_some_and __) );
           ( "Guide_tables.rows: one row per checkpoint" >:: fun _ ->
             let dir = Lazy.force mail_glitch in
             let ids = Result.get_ok (Plan_dir.checkpoint_ids dir) in
             assert_that
               (Guide_tables.rows ~plan_dir:dir ids)
               (is_ok_and_holds (size_is (List.length ids))) );
           ( "Guide_tables.needs: new_game chain needs no existing save"
           >:: fun _ ->
             let dir = plan_dir "autostory" in
             let ids = Result.get_ok (Plan_dir.checkpoint_ids dir) in
             assert_that
               (Guide_tables.needs ~plan_dir:dir ids)
               (is_ok_and_holds
                  (text
                     "- no existing save (starts a new game from the title \
                      screen)")) );
           ( "Guide_tables.needs: sub-chain after new_game still lists save \
              needs"
           >:: fun _ ->
             let dir = plan_dir "autostory" in
             assert_that
               (Guide_tables.needs ~plan_dir:dir
                  [ "06.02-vermilion-gym-puzzle" ])
               (is_ok_and_holds (contains_substring "a member knows cut")) );
           ( "Guide_tables.needs: species used before a later daycare_take \
              stays needed"
           >:: fun ctx ->
             let dir = synthetic_daycare_dir ctx in
             assert_that
               (Guide_tables.needs ~plan_dir:dir
                  [ "01-use-parasect"; "02-take-parasect" ])
               (is_ok_and_holds
                  (contains_substring "- parasect in the party (party_swap)"))
           );
           ( "Guide_tables.needs: species taken by daycare_take before use is \
              not a start need"
           >:: fun ctx ->
             let dir = synthetic_daycare_dir ctx in
             assert_that
               (Guide_tables.needs ~plan_dir:dir
                  [ "02-take-parasect"; "01-use-parasect" ])
               (is_ok_and_holds
                  (text
                     "- 1 free party slot (joining: parasect in \
                      02-take-parasect)")) );
           ( "Console_session.starts_new_game: 01.01 does, 01.02 does not"
           >:: fun _ ->
             let dir = plan_dir "autostory" in
             let starts id =
               Result.map Console_session.starts_new_game
                 (Plan_dir.load_plan ~plan_dir:dir id)
             in
             assert_that
               (starts "01.01-new-game", starts "01.02-bedroom-save")
               (equal_to (Ok true, Ok false)) );
           ( "Chain_needs.needs: every FRLG program's chain reads" >:: fun _ ->
             let unreadable (program, dir) =
               Result.fold
                 ~ok:(fun _ -> None)
                 ~error:(fun e -> Some (program ^ ": " ^ e))
                 (Chain_needs.needs dir)
             in
             assert_that
               (List.filter_map unreadable (plan_folders ()))
               (equal_to ~printer:(String.concat "; ") []) );
         ])
