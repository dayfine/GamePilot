(* The game opened on another Switch in a console run: error 2819-0042 comes up
   over the egg hatch ride (console B, 2026-12-23) or stands before the soft
   reset. The run ends there as a repeating failure and nothing more is
   pressed, where the ride went on to its step limit and the soft reset then
   pressed A + B + PLUS + MINUS into the error and HOME. The screens are the
   scripted overworld with the error's recorded probes from a time on. *)

open OUnit2
open Matchers
open Frlg_series
open Frlg_overworld_fixtures
module S = Scripted_screen
module Run = Live_checkpoint

let guarded : Guarded_run.t =
  {
    log = ignore;
    held = Frlg_actions.Unsaved_shiny.create ();
    reset_mode = Mgba;
  }

let picture : Wire.box =
  { x = 0.09375; y = 0.00462963; w = 0.8125; h = 0.962963 }

let probes_of name =
  Image_probe_fixtures.read_image_probes "licence_in_use.probes.jsonl"
  |> List.find (fun (image, _) -> Filename.basename image = name)
  |> snd

let riding = probes_of "before-riding.jpg"
let suspended = probes_of "suspended-1687.jpg"

type ended = {
  outcome : Run.outcome;
  presses : S.press list;
  frames_saved : int;
}

(* [body] as a console run's steps, the error up from [error_at_ms] on. *)
let run ~error_at_ms body =
  let screen = S.create ~frame_ms:16 () in
  screen.more_probes <-
    (fun ~subscribed:_ _ ->
      if screen.clock_ms >= error_at_ms then suspended else riding);
  let saved = ref 0 in
  let outcome =
    S.run screen (fun () ->
        Guarded_run.stop_if_licence_in_use guarded ~picture
          ~save_failure:(fun () -> incr saved)
          (fun () ->
            body ();
            Run.Passed { goal = None; at = None }))
  in
  { outcome; presses = screen.presses; frames_saved = !saved }

let ride () =
  ignore
    (Frlg_actions.Egg_hatch_ride.ride ~log:ignore ~max_steps:7000 () : bool)

let return_to_save () =
  ignore
    (Console_session.after ~log:ignore ~next_frame:None [ Return_to_save ]
      : (unit, string) result)

let error_at_ms = 20_000
let ride_ended = lazy (run ~error_at_ms ride)
let reset_ended = lazy (run ~error_at_ms:0 return_to_save)
let int = equal_to ~printer:string_of_int

let is_licence_stop =
  matching ~msg:"a failed run"
    (function
      | Run.Failed { reason; repeats; _ } -> Some (reason, repeats)
      | Run.Passed _ -> None)
    (pair
       (equal_to ~printer:Fun.id Switch.Licence_in_use.message)
       (equal_to ~printer:string_of_bool true))

let test_ride_error _ =
  assert_that (Lazy.force ride_ended).outcome is_licence_stop

let test_ride_presses _ =
  let { presses; _ } = Lazy.force ride_ended in
  assert_that presses (not_ is_empty);
  assert_that
    (List.filter (fun (p : S.press) -> p.at_ms >= error_at_ms) presses)
    is_empty

let test_reset_error _ =
  assert_that (Lazy.force reset_ended).outcome is_licence_stop

let test_reset_presses _ = assert_that (Lazy.force reset_ended).presses is_empty

let test_failure_saved _ =
  assert_that (Lazy.force reset_ended).frames_saved (int 1)

(* The same reset with the game not suspended does press. *)
let test_reset_without_error _ =
  let { presses; _ } = run ~error_at_ms:max_int return_to_save in
  assert_that presses (not_ is_empty)

let () =
  run_test_tt_main
    ("licence_stop"
    >::: [
           "the ride: its own error, repeating" >:: test_ride_error;
           "the ride: no press once the error is up" >:: test_ride_presses;
           "the soft reset: the same error" >:: test_reset_error;
           "the soft reset: nothing pressed" >:: test_reset_presses;
           "the failure frame is saved once" >:: test_failure_saved;
           "without the error the soft reset presses"
           >:: test_reset_without_error;
         ])
