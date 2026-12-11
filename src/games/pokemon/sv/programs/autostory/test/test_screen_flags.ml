(* Sv_autostory.Screen_flags: "no_talk_shows" read on a screen, and the
   flags a plan's skip_if may name, checked when the plans load. *)

open OUnit2
open Matchers
module Flags = Sv_autostory.Screen_flags
module Screen = Sv_walk.Walk_and_talk_steps

let screen ~overworld dialog = { Screen.nothing with overworld; dialog }

let holds_cases =
  let no_talk = Flags.no_talk_shows in
  [
    ( "no_talk_shows on the free overworld" >:: fun _ ->
      assert_that
        (Flags.holds (screen ~overworld:true No_dialog) no_talk)
        (equal_to true) );
    ( "no_talk_shows not over a dialog box" >:: fun _ ->
      assert_that
        (Flags.holds (screen ~overworld:true Finished) no_talk)
        (equal_to false) );
    ( "no_talk_shows not in a scene or battle (no minimap)" >:: fun _ ->
      assert_that
        (Flags.holds (screen ~overworld:false No_dialog) no_talk)
        (equal_to false) );
    ( "an unknown flag never holds" >:: fun _ ->
      assert_that
        (Flags.holds (screen ~overworld:true No_dialog) "talk_shows")
        (equal_to false) );
  ]

let plan_with skip_if =
  let event =
    Printf.sprintf
      {|{"id": "call", "kind": "mash_until_overworld", "args": {},
         "skip_if": [%s]}|}
      (String.concat ", " (List.map (Printf.sprintf "%S") skip_if))
  in
  let json =
    Printf.sprintf
      {|{"format": "gamepilot-checkpoint/1", "game": "sv", "execution": {},
         "metadata": {"phase": "testing"},
         "checkpoint": {"id": "x", "title": "x", "events": [%s]}}|}
      event
  in
  match
    Sv_engine.Plan_decode.decode ~source:"x" (Yojson.Safe.from_string json)
  with
  | Ok plan -> plan
  | Error e -> assert_failure e

let check_cases =
  [
    ( "a plan naming no_talk_shows passes the check" >:: fun _ ->
      assert_that
        (Flags.check [ plan_with [ "no_talk_shows" ] ])
        (equal_to (Ok ())) );
    ( "a plan naming an unknown flag is refused, with its event" >:: fun _ ->
      assert_that
        (Flags.check [ plan_with [ "grunt_beaten" ] ])
        (equal_to
           (Error
              "x event call: unknown skip_if flag \"grunt_beaten\" (known: \
               no_talk_shows)")) );
  ]

let () = run_test_tt_main ("SV screen flags" >::: holds_cases @ check_cases)
