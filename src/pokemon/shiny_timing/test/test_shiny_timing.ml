(* Unit and scripted effect-handler tests for Pokemon_shiny_timing.Shiny_timing:
   gap_since timestamp arithmetic, classify_ms window boundaries and incomplete
   states, verdict_to_string, format_ms, and the generic detect loop.

   The fake effect handler in run_with_frames stands in for the live daemon: it
   records subscribed/unsubscribed probe ids and the await timeout, and feeds a
   scripted list of synthetic frames to Effects.await until the predicate holds
   or the list ends (Timeout). *)

open OUnit2
open Matchers
module T = Pokemon_shiny_timing.Shiny_timing

let is_verdict ~msg = equal_to ~msg ~printer:T.verdict_to_string
let is_string ~msg = equal_to ~msg ~printer:Fun.id
let is_float_opt ~msg = equal_to ~msg ~printer:T.format_ms

let is_string_list ~msg =
  equal_to ~msg ~printer:(fun xs -> "[" ^ String.concat "; " xs ^ "]")

let is_int_opt ~msg =
  equal_to ~msg ~printer:(function None -> "None" | Some n -> string_of_int n)

let sample_thresholds : T.thresholds =
  { shiny_delay_ms = 3900.; min_margin_ms = 300.; max_margin_ms = 500. }

let test_gap_since _ =
  assert_that
    (T.gap_since ~t_ms:500. None)
    (is_float_opt ~msg:"no start gives None" None);
  assert_that
    (T.gap_since ~t_ms:400. (Some 500.))
    (is_float_opt ~msg:"t_ms before start gives None" None);
  assert_that
    (T.gap_since ~t_ms:500. (Some 500.))
    (is_float_opt ~msg:"equal timestamps give 0" (Some 0.));
  assert_that
    (T.gap_since ~t_ms:4400. (Some 500.))
    (is_float_opt ~msg:"elapsed ms" (Some 3900.))

let test_classify_ms _ =
  let classify ~finished ms =
    T.classify_ms ~thresholds:sample_thresholds ~finished ms
  in
  assert_that
    (classify ~finished:false (Some 3900.))
    (is_verdict ~msg:"unfinished is Unknown" T.Unknown);
  assert_that
    (classify ~finished:true None)
    (is_verdict ~msg:"missing duration is Unknown" T.Unknown);
  assert_that
    (classify ~finished:true (Some 3599.))
    (is_verdict ~msg:"just below window is Not_shiny" T.Not_shiny);
  assert_that
    (classify ~finished:true (Some 3600.))
    (is_verdict ~msg:"at lower bound is Shiny" T.Shiny);
  assert_that
    (classify ~finished:true (Some 3900.))
    (is_verdict ~msg:"at target is Shiny" T.Shiny);
  assert_that
    (classify ~finished:true (Some 4400.))
    (is_verdict ~msg:"at upper bound is Shiny" T.Shiny);
  assert_that
    (classify ~finished:true (Some 4401.))
    (is_verdict ~msg:"just above window is Not_shiny" T.Not_shiny)

let test_formatting _ =
  assert_that (T.verdict_to_string T.Shiny) (is_string ~msg:"shiny" "shiny");
  assert_that
    (T.verdict_to_string T.Not_shiny)
    (is_string ~msg:"not_shiny" "not_shiny");
  assert_that
    (T.verdict_to_string T.Unknown)
    (is_string ~msg:"unknown" "unknown");
  assert_that (T.format_ms None) (is_string ~msg:"none" "none");
  assert_that (T.format_ms (Some 0.)) (is_string ~msg:"0ms" "0ms");
  assert_that (T.format_ms (Some 3828.4)) (is_string ~msg:"rounded" "3828ms")

let run_with_frames frames f =
  let remaining = ref frames in
  let subscribed = ref [] in
  let unsubscribed = ref [] in
  let seen_timeout = ref None in
  let rec feed pred =
    match !remaining with
    | [] -> Effects.Timeout
    | hd :: tl ->
        remaining := tl;
        if pred hd then Effects.Holds hd else feed pred
  in
  let result =
    Effect.Deep.match_with f ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            match eff with
            | Effects.Subscribe specs ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let ids =
                      List.map (fun (p : Wire.probe_spec) -> p.id) specs
                    in
                    subscribed := !subscribed @ ids;
                    Effect.Deep.continue k ids)
            | Effects.Unsubscribe ids ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    unsubscribed := !unsubscribed @ ids;
                    Effect.Deep.continue k ids)
            | Effects.Await (pred, timeout_ms) ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    seen_timeout := Some timeout_ms;
                    Effect.Deep.continue k (feed pred))
            | _ -> None);
      }
  in
  (result, !subscribed, !unsubscribed, !seen_timeout)

let dummy_probe id : Wire.probe_spec =
  Wire.color_stats_probe ~id
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Wire.Every

let frame seq t_ms : Effects.measurements = { seq; t_ms; probes = [] }

type fake_state = {
  start_ms : float option;
  duration_ms : float option;
  done_ : bool;
}

let fake_init = { start_ms = None; duration_ms = None; done_ = false }

let fake_step ~(frame : Effects.measurements) s =
  match s.start_ms with
  | None -> { s with start_ms = Some frame.t_ms }
  | Some _ ->
      {
        s with
        duration_ms = T.gap_since ~t_ms:frame.t_ms s.start_ms;
        done_ = true;
      }

let fake_classify s =
  T.classify_ms ~thresholds:sample_thresholds ~finished:s.done_ s.duration_ms

let test_detect_finishes _ =
  let probes = [ dummy_probe "p1"; dummy_probe "p2" ] in
  let frames = [ frame 1 100.; frame 2 4000.; frame 3 9999. ] in
  let verdict, sub, unsub, timeout =
    run_with_frames frames (fun () ->
        T.detect ~probes ~timeout_ms:12_000 ~init:fake_init ~step:fake_step
          ~is_finished:(fun s -> s.done_)
          ~classify:fake_classify ())
  in
  assert_that verdict (is_verdict ~msg:"classified shiny" T.Shiny);
  assert_that sub (is_string_list ~msg:"subscribed probes" [ "p1"; "p2" ]);
  assert_that unsub (is_string_list ~msg:"unsubscribed probes" [ "p1"; "p2" ]);
  assert_that timeout (is_int_opt ~msg:"timeout passed" (Some 12_000))

let test_detect_timeout _ =
  let probes = [ dummy_probe "p1" ] in
  let frames = [ frame 1 100. ] in
  let verdict, sub, unsub, timeout =
    run_with_frames frames (fun () ->
        T.detect ~probes ~timeout_ms:5_000 ~init:fake_init ~step:fake_step
          ~is_finished:(fun s -> s.done_)
          ~classify:fake_classify ())
  in
  assert_that verdict (is_verdict ~msg:"timeout gives Unknown" T.Unknown);
  assert_that sub (is_string_list ~msg:"subscribed probes" [ "p1" ]);
  assert_that unsub (is_string_list ~msg:"unsubscribed on timeout" [ "p1" ]);
  assert_that timeout (is_int_opt ~msg:"timeout passed" (Some 5_000))

let suite =
  "shiny_timing"
  >::: [
         "gap_since" >:: test_gap_since;
         "classify_ms" >:: test_classify_ms;
         "formatting" >:: test_formatting;
         "detect_finishes" >:: test_detect_finishes;
         "detect_timeout" >:: test_detect_timeout;
       ]

let () = run_test_tt_main suite
