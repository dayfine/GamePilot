(* Ability_gate: a walk by dash only after a checkpoint whose titan battle
   unlocks it, in run order; and the program's own plans pass. The plans are
   JSON literals decoded as the series decodes its files. *)

open OUnit2
open Matchers
module Gate = Sv_autostory_series.Ability_gate

let plan id events =
  let json =
    Printf.sprintf
      {|{"format": "gamepilot-checkpoint/1", "game": "sv", "execution": {},
         "checkpoint": {"id": %S, "title": "t", "events": [%s]}}|}
      id
      (String.concat ", " events)
  in
  match
    Sv_engine.Plan_decode.decode ~source:id (Yojson.Safe.from_string json)
  with
  | Ok p -> p
  | Error e -> assert_failure e

let titan ?(unlocks = "") () =
  Printf.sprintf
    {|{"id": "titan", "kind": "titan_battle", "why": "w", "args": {%s}}|}
    (if unlocks = "" then "" else Printf.sprintf {|"unlocks": [%S]|} unlocks)

let walk by =
  Printf.sprintf
    {|{"id": "go", "kind": "walk", "why": "w",
       "args": {"by": %S, "legs": [[0, 2000]]}}|}
    by

let ride_dashing =
  {|{"id": "go", "kind": "walk", "why": "w",
     "args": {"by": "ride", "map": "m", "dash_from_px": 80,
              "route": [{"name": "a", "to": [1, 2]}]}}|}

let refusal id =
  id
  ^ ": event go: by \"dash\" needs Koraidon's or Miraidon's dash ability, \
     which no checkpoint before this one unlocks (a titan_battle's \
     \"unlocks\")."

let passes plans _ = assert_that (Gate.check plans) (equal_to (Ok ()))

let refused plans id _ =
  assert_that (Gate.check plans)
    (is_error_and_holds (equal_to ~printer:Fun.id (refusal id)))

let plan_dir = "../../plans"

(* In run order, as the series reads the folder. *)
let program_plans _ =
  let module Folder = Engine_series.Plan_folder in
  let load id =
    match Sv_engine.Plan_decode.load (Folder.plan_file ~plan_dir id) with
    | Ok p -> p
    | Error e -> assert_failure e
  in
  match Folder.checkpoint_ids plan_dir with
  | Error e -> assert_failure e
  | Ok ids -> assert_that (Gate.check (List.map load ids)) (equal_to (Ok ()))

let () =
  run_test_tt_main
    ("SV ability gate"
    >::: [
           "a dash after the checkpoint that unlocks it"
           >:: passes
                 [
                   plan "01" [ titan ~unlocks:"dash" () ];
                   plan "02" [ walk "dash" ];
                 ];
           "a dash in the unlocking checkpoint itself refused"
           >:: refused
                 [ plan "01" [ titan ~unlocks:"dash" (); walk "dash" ] ]
                 "01";
           "a dash before the unlock refused"
           >:: refused
                 [
                   plan "01" [ walk "dash" ];
                   plan "02" [ titan ~unlocks:"dash" () ];
                 ]
                 "01";
           "another ability's unlock does not give dash"
           >:: refused
                 [
                   plan "01" [ titan ~unlocks:"swim" () ];
                   plan "02" [ walk "dash" ];
                 ]
                 "02";
           "a titan with no unlocks gives nothing"
           >:: refused
                 [ plan "01" [ titan () ]; plan "02" [ walk "dash" ] ]
                 "02";
           "rides need no unlock" >:: passes [ plan "01" [ walk "ride" ] ];
           "a ride's dash_from_px after the unlock"
           >:: passes
                 [
                   plan "01" [ titan ~unlocks:"dash" () ];
                   plan "02" [ ride_dashing ];
                 ];
           ( "a ride's dash_from_px before the unlock refused" >:: fun _ ->
             assert_that
               (Gate.check [ plan "01" [ ride_dashing ] ])
               (is_error_and_holds
                  (equal_to ~printer:Fun.id
                     "01: event go: \"dash_from_px\" needs Koraidon's or \
                      Miraidon's dash ability, which no checkpoint before this \
                      one unlocks (a titan_battle's \"unlocks\").")) );
           "the program's own plans pass" >:: program_plans;
         ])
