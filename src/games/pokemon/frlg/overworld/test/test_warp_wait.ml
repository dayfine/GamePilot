(* Warp_wait on a fake timeline of synthetic fade-box Solid_color frames in
   place of a daemon: verifies that doorway step-out is timed from the final
   room's first lit frame (not the map preview's) and that no_warp_fade
   triggers hold_again once. *)

open OUnit2
open Matchers
open Frlg_overworld

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let error_cause = function Error c -> Some c | Ok _ -> None
let rgb v : Wire.rgb = { r = v; g = v; b = v }

let fade_frame t_ms ~mean ~stddev : Effects.measurements =
  {
    seq = int_of_float t_ms;
    t_ms;
    probes =
      [
        ( Frlg_readers.Screen_facts.fade_id,
          Wire.Color_stats { mean = rgb mean; stddev = rgb stddev } );
      ];
  }

let black t_ms = fade_frame t_ms ~mean:0. ~stddev:0.
let white t_ms = fade_frame t_ms ~mean:255. ~stddev:0.
let dim_lit t_ms = fade_frame t_ms ~mean:40. ~stddev:20.
let full_lit t_ms = fade_frame t_ms ~mean:120. ~stddev:20.

(* Fake daemon over a scripted frame list: [Await] scans ahead for a matching
   frame within [ms] and advances the clock to it; on timeout it leaves later
   frames for subsequent waits and records the timeout duration. *)
let run_timeline (frames : Effects.measurements list) f =
  let clock = ref 0. in
  let remaining = ref frames in
  let timeouts = ref [] in
  let rec find pred deadline = function
    | (frame : Effects.measurements) :: rest when frame.t_ms <= deadline ->
        if pred frame then Some (frame, rest) else find pred deadline rest
    | _ -> None
  in
  let await pred ms =
    match find pred (!clock +. float_of_int ms) !remaining with
    | Some (frame, rest) ->
        remaining := rest;
        clock := frame.t_ms;
        Effects.Holds frame
    | None ->
        timeouts := ms :: !timeouts;
        Effects.Timeout
  in
  let effc (type a) (e : a Effect.t) =
    let answer (v : a) =
      Some
        (fun (k : (a, _) Effect.Deep.continuation) -> Effect.Deep.continue k v)
    in
    match e with
    | Effects.Now -> answer !clock
    | Effects.Await (pred, ms) -> answer (await pred ms)
    | _ -> None
  in
  let result = Effect.Deep.try_with f () { effc } in
  (result, List.rev !timeouts)

let fired_fade () =
  let w = Grid_walker.Watch_along.create Warp_wait.faded in
  Grid_walker.Watch_along.see w (black 0.);
  w

(* Preview warp: preview first lit at 500ms, preview fade at 1200ms, final room
   first lit at 2000ms, full light at 2200ms, still by 2450ms. *)
let preview_frames =
  [ dim_lit 500.; black 1200.; dim_lit 2000.; full_lit 2200.; full_lit 2450. ]

(* Plain warp: first lit at 500ms, full light at 700ms, still by 950ms. *)
let plain_frames = [ dim_lit 500.; full_lit 700.; full_lit 950. ]

let ints =
  equal_to ~printer:(fun l -> String.concat ";" (List.map string_of_int l))

let preview_wait ~steps_out () =
  run_timeline preview_frames (fun () ->
      Warp_wait.wait_out ~log:ignore (fired_fade ()) ~preview:true ~steps_out)

let plain_wait ~steps_out () =
  run_timeline plain_frames (fun () ->
      Warp_wait.wait_out ~log:ignore (fired_fade ()) ~preview:false ~steps_out)

let hold_again_succeeds () =
  let held_again = ref 0 in
  let initial = Grid_walker.Watch_along.create Warp_wait.faded in
  let result, _ =
    run_timeline plain_frames (fun () ->
        Warp_wait.wait_out_or_hold_again ~log:ignore
          ~hold_again:(fun () ->
            incr held_again;
            fired_fade ())
          initial ~preview:false ~steps_out:false)
  in
  (result, !held_again)

let () =
  run_test_tt_main
    ("warp_wait"
    >::: [
           ( "Warp_wait.faded: true on black frame" >:: fun _ ->
             assert_that (Warp_wait.faded (black 0.)) (equal_to true) );
           ( "Warp_wait.faded: true on white frame" >:: fun _ ->
             assert_that (Warp_wait.faded (white 0.)) (equal_to true) );
           ( "Warp_wait.faded: false on lit frame" >:: fun _ ->
             assert_that (Warp_wait.faded (full_lit 0.)) (equal_to false) );
           ( "wait_out with preview and steps_out succeeds" >:: fun _ ->
             let res, _ = preview_wait ~steps_out:true () in
             assert_that res is_ok );
           ( "wait_out with preview and steps_out times step_out from last \
              fade, not preview lit"
           >:: fun _ ->
             let _, timeouts = preview_wait ~steps_out:true () in
             assert_that timeouts (ints [ Map_previews.fade_gap_ms; 550 ]) );
           ( "wait_out with preview and steps_out:false has no step_out wait"
           >:: fun _ ->
             let _, timeouts = preview_wait ~steps_out:false () in
             assert_that timeouts (ints [ Map_previews.fade_gap_ms ]) );
           ( "wait_out without preview and steps_out:true sleeps remaining \
              door_step_out_ms"
           >:: fun _ ->
             let _, timeouts = plain_wait ~steps_out:true () in
             assert_that timeouts (ints [ 550 ]) );
           ( "wait_out_or_hold_again succeeds after holding again" >:: fun _ ->
             let res, _ = hold_again_succeeds () in
             assert_that res is_ok );
           ( "wait_out_or_hold_again calls hold_again once on no_warp_fade"
           >:: fun _ ->
             let _, count = hold_again_succeeds () in
             assert_that count (equal_to ~printer:string_of_int 1) );
           ( "wait_out fails no_warp_fade when fade never arrives" >:: fun _ ->
             let initial = Grid_walker.Watch_along.create Warp_wait.faded in
             let res, _ =
               run_timeline [] (fun () ->
                   Warp_wait.wait_out ~log:ignore initial ~preview:false
                     ~steps_out:false)
             in
             assert_that res
               (matching error_cause
                  (match_cause ~code:(equal_to "no_warp_fade") ~detail:__
                     ~repeats:__)) );
         ])
