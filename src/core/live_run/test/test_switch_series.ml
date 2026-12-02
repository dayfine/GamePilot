(* Typed unit tests for Live_run.Switch_series: ending_of and
   run_reload_steps. [fake_reload_game_steps] stands in for the Switch console
   reload steps (closing the running game from HOME, relaunching it, and
   entering the in-game save from the title screen), recording each call in
   [trace] and returning configurable [Ok ()] / [Error _] outcomes. *)

open OUnit2
open Matchers

type outcome = Passed | Failed of { at : string; reason : string }

let result_of = function
  | Passed -> Ok ()
  | Failed { at; reason } -> Error (at, reason)

(* Re-declared so [ppx_deriving] derives [pp_ending], the printer for a
   mismatch. *)
type ending = Run_record.ending = {
  result : string;
  at : string;
  reason : string;
}
[@@deriving show]

let fake_reload_game_steps ~trace ?(park = Ok ()) ?(start = Ok ())
    ?(enter = Ok ()) () : Switch_series.reload_game_steps =
  {
    park_and_close =
      (fun () ->
        trace := "park_and_close" :: !trace;
        park);
    start_game =
      (fun () ->
        trace := "start_game" :: !trace;
        start);
    enter_save =
      (fun () ->
        trace := "enter_save" :: !trace;
        enter);
  }

let test_reload_steps_ok _ =
  let trace = ref [] in
  let res =
    Switch_series.run_reload_steps ~log:ignore
      (fake_reload_game_steps ~trace ())
  in
  assert_that res (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  assert_that (List.rev !trace)
    (equal_to ~printer:[%show: string list]
       ~msg:"reload steps run in order: close, launch, enter save"
       [ "park_and_close"; "start_game"; "enter_save" ])

let test_reload_steps_stops_on_close_error _ =
  let trace = ref [] in
  let res =
    Switch_series.run_reload_steps ~log:ignore
      (fake_reload_game_steps ~trace ~park:(Error "no HOME") ())
  in
  assert_that res (is_error_and_holds (equal_to ~printer:Fun.id "no HOME"));
  assert_that (List.rev !trace)
    (equal_to ~printer:[%show: string list]
       ~msg:"park_and_close error stops before start_game" [ "park_and_close" ])

let test_reload_steps_stops_on_start_error _ =
  let trace = ref [] in
  let res =
    Switch_series.run_reload_steps ~log:ignore
      (fake_reload_game_steps ~trace ~start:(Error "launch failed") ())
  in
  assert_that res
    (is_error_and_holds (equal_to ~printer:Fun.id "launch failed"));
  assert_that (List.rev !trace)
    (equal_to ~printer:[%show: string list]
       ~msg:"start_game error stops before enter_save"
       [ "park_and_close"; "start_game" ])

let test_reload_steps_propagates_enter_error _ =
  let trace = ref [] in
  let res =
    Switch_series.run_reload_steps ~log:ignore
      (fake_reload_game_steps ~trace ~enter:(Error "title timeout") ())
  in
  assert_that res
    (is_error_and_holds (equal_to ~printer:Fun.id "title timeout"));
  assert_that (List.rev !trace)
    (equal_to ~printer:[%show: string list]
       ~msg:"enter_save runs after close and launch"
       [ "park_and_close"; "start_game"; "enter_save" ])

let () =
  run_test_tt_main
    ("switch_series"
    >::: [
           ( "ending_of formats passing outcome" >:: fun _ ->
             assert_that
               (Switch_series.ending_of ~result_of "01-save run 1" Passed)
               (equal_to ~printer:[%show: string * ending]
                  ~msg:"line and ending"
                  ( "PASS 01-save run 1",
                    { Run_record.result = "pass"; at = ""; reason = "" } )) );
           ( "ending_of formats failing outcome" >:: fun _ ->
             assert_that
               (Switch_series.ending_of ~result_of "01-save run 1"
                  (Failed { at = "#1 save"; reason = "timeout" }))
               (equal_to ~printer:[%show: string * ending]
                  ~msg:"line and ending"
                  ( "FAIL 01-save run 1 at #1 save: timeout",
                    {
                      Run_record.result = "fail";
                      at = "#1 save";
                      reason = "timeout";
                    } )) );
           "run_reload_steps runs close, start, enter_save in order"
           >:: test_reload_steps_ok;
           "run_reload_steps stops on park_and_close error"
           >:: test_reload_steps_stops_on_close_error;
           "run_reload_steps stops on start_game error"
           >:: test_reload_steps_stops_on_start_error;
           "run_reload_steps propagates enter_save error"
           >:: test_reload_steps_propagates_enter_error;
         ])
