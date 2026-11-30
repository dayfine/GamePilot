(* Replays console A's run 2026-11-29-01-static-rng-testing-12, attempts 1 and
   2 (shiny Latios at adv 2437 and 1141, trigger_model=continuous): both lost
   the target at the final 1PK re-anchor with "Static_rng_trigger: no target
   advance with a confirm gap both blink phase ends agree on" before #477.

   Each attempt's two 1PK re-identifications (the first anchor in the chamber
   and the final re-anchor) run on their recorded wire-log slices and lock the
   anchors the console logged. The continuous model finds no confirm from
   either final anchor (the pre-#477 failure). Attempt 1 is now rescued:
   Trigger_wait triggers adv 2437 on the reset model, its presses after the
   re-anchor ended and within clock drift of the first plan's. Attempt 2 is not:
   its final re-anchor took 145 s against a 120 s lead and locked past the
   first plan's timeline start, so no model reaches adv 1141 from it.

   Re-record: python3 dev/replay_fixtures/cut_wire_slice.py <run>/wire.jsonl
   FIRST-LAST | gzip -9n, FIRST the line of the re-identification's
   bdsp_eye_chamber subscribe and LAST the reply to its unsubscribe
   (testing-12: attempt 1 14895-17406 and 63103-66288, attempt 2 77994-81210
   and 94064-98442), to testing12_<attempt>_<first|final>.wire.jsonl.gz. *)

open OUnit2
open Matchers
module SRT = Bdsp_blink_rng.Static_rng_trigger
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module TW = Bdsp_static_rng.Trigger_wait

(* Re-declared so [ppx_test_matcher] derives [match_anchor]. *)
type anchor = ICR.anchor = {
  base_state : Bdsp_rng.Xorshift128.state;
  anchor_time_ms : float;
  advances_to_first_blink : int;
  advances_to_last_blink : int;
  next_pokemon_blink_min_seconds : float;
  next_pokemon_blink_max_seconds : float;
  fitted_tick_seconds : float;
  gaps : Bdsp_rng.Blink_extraction.frame_gap list;
}
[@@deriving test_matcher]

(* Re-declared for [show]. *)
type model = Bdsp_blink_rng.Static_trigger_model.t = Reset | Continuous
[@@deriving show]

(* The chamber eye probe as the console subscribed it. *)
let target : Bdsp_readers.Eye_blink_reader.target =
  {
    id = "bdsp_eye_chamber";
    box =
      {
        x = 0.493;
        y = 0.539;
        w = 0.030000000000000027;
        h = 0.04400000000000004;
      };
    template =
      "d952b194401edc44ebc7c339fd716135ca489c34fe797128b059c1d60ebc7f4b";
  }

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* Static_rng.reidentify_with_bounds as the console ran it: default bounds and
   timeouts, the program's 0.20 blink-depth threshold. *)
let reid_threshold = 0.20

let replayed_anchor ~file ~base_state ~search_min ~search_max =
  let base = ICR.default_config ~picture ~target ~base_state in
  let cfg =
    {
      base with
      bounds = { base.bounds with search_min; search_max };
      threshold = reid_threshold;
    }
  in
  let log =
    match Replay.log_of_file file with Ok l -> l | Error e -> assert_failure e
  in
  match Replay.run log (fun () -> ICR.run cfg) with
  | Ok a -> a
  | Error e -> assert_failure (file ^ ": " ^ e)
  | exception Replay.Divergence e -> assert_failure (file ^ " diverged: " ^ e)

(* What the console's log line printed for a locked anchor: its advance, tick
   and Pokémon blink-phase window ("adv=N (tick=Ts, pk_phase=[L..H]s)"). *)
type logged_anchor = { adv : int; tick : float; pk_min : float; pk_max : float }

(* The log prints the tick to 4 decimals and the phase to 2. *)
let logged_epsilon = 0.005
let near expected = float_equal ~epsilon:logged_epsilon expected

let is_logged_anchor l : anchor matcher =
  match_anchor ~base_state:__ ~anchor_time_ms:__ ~advances_to_first_blink:__
    ~advances_to_last_blink:(equal_to ~printer:string_of_int l.adv)
    ~next_pokemon_blink_min_seconds:(near l.pk_min)
    ~next_pokemon_blink_max_seconds:(near l.pk_max)
    ~fitted_tick_seconds:(near l.tick) ~gaps:__

(* bdsp.static_rng target=latios shiny=any delay_ms=200 advance_offset=+0
   trigger_model=continuous. *)
let tcfg : SRT.config =
  let latios = Option.get (Bdsp_rng.Static_targets.find "latios") in
  let base =
    SRT.default_config ~target:latios
      ~accept:(Bdsp_static_rng.Static_rng_options.accept_pokemon Any)
  in
  { base with aim_offset_ms = 200.; trigger_model = Continuous }

(* What the replay shows became of the attempt's target. *)
type verdict =
  | Rescued
      (** #477: the final anchor still reaches the first plan's timeline start,
          so the reset model triggers the target. *)
  | Lost_to_late_reanchor
      (** The final re-anchor ran past the first plan's cry-dialog open: its
          anchor is beyond the timeline start, so no model reaches the target
          and the attempt is lost whichever model triggers. *)

type attempt = {
  name : string;
  seed : Bdsp_rng.Xorshift128.state;
  first_anchor : logged_anchor;  (** The console's "Anchor locked at" line. *)
  final_bounds : int * int;  (** The console's final re-anchor window. *)
  final_anchor : logged_anchor;
      (** The console's "Final 1PK anchor locked at" line. *)
  reanchor_done_ms : float;
      (** Daemon time of the final re-anchor's unsubscribe reply. *)
  target_adv : int;
  verdict : verdict;
}

let no_confirm =
  "Static_rng_trigger: no target advance with a confirm gap both blink phase \
   ends agree on"

let no_reachable =
  "Static_rng_trigger: no reachable target advance in search range"

(* How far the final plan's confirm may sit from the first plan's: the clock
   drift the final re-anchor removes (testing-12 attempt 1: tick 1.0165 s at
   the first anchor, 1.0199 s at the final one, 27 minutes apart, moved the
   confirm 10.0 s). *)
let max_drift_ms = 15_000.
let reset = { tcfg with trigger_model = Reset }
let fixture a which = Printf.sprintf "testing12_%s_%s.wire.jsonl" a.name which

let replayed_anchors a =
  let first =
    replayed_anchor ~file:(fixture a "first") ~base_state:a.seed ~search_min:50
      ~search_max:10_000
  in
  assert_that first (is_logged_anchor a.first_anchor);
  let search_min, search_max = a.final_bounds in
  let final =
    replayed_anchor ~file:(fixture a "final") ~base_state:a.seed ~search_min
      ~search_max
  in
  assert_that final (is_logged_anchor a.final_anchor);
  (first, final)

type trigger_run = {
  result : (SRT.outcome, string) result;
  logs : string list;
  presses : float list;
  bounds : (int * int) option;
}

(* Trigger_wait from the first anchor, the final re-anchor answered with the
   replayed one. *)
let run_trigger_wait first final =
  let bounds = ref None in
  let presses = ref [] in
  let logs = ref [] in
  let result =
    Fake_trigger_clock.with_clock ~presses ~t0:first.ICR.anchor_time_ms
      (fun () ->
        TW.run ~picture
          ~log:(fun l -> logs := l :: !logs)
          ~wall_now_ms:(fun () -> 0)
          ~on_phase:(fun ~phase:_ ?target:_ ?countdowns:_ () -> ())
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:(fun ~search_min ~search_max ->
            bounds := Some (search_min, search_max);
            Ok final)
          tcfg first)
  in
  { result; logs = !logs; presses = List.rev !presses; bounds = !bounds }

let ms = Printf.sprintf "%.1f ms"
let show_bounds (lo, hi) = Printf.sprintf "[%d..%d]" lo hi

let check_rescued a (p0 : SRT.plan) run =
  let p =
    match run.result with Ok o -> o.SRT.plan | Error e -> assert_failure e
  in
  assert_that p.model (equal_to ~printer:show_model Reset);
  assert_that p.hit.advances (equal_to ~printer:string_of_int a.target_adv);
  assert_that p.timeline_start_advance
    (equal_to ~printer:string_of_int p0.timeline_start_advance);
  let fallback_line =
    Printf.sprintf
      "No continuous confirm from the final anchor (%s); triggering adv=%d on \
       the reset model."
      no_confirm a.target_adv
  in
  assert_that
    (List.filter (String.equal fallback_line) run.logs)
    (one (equal_to fallback_line));
  assert_that run.presses
    (elements_are [ equal_to ~printer:ms p.open_t_ms; equal_to p.confirm_t_ms ]);
  assert_that p.open_t_ms (gt (module Float_ord) a.reanchor_done_ms);
  assert_that p.confirm_t_ms (float_equal ~epsilon:max_drift_ms p0.confirm_t_ms)

let check_lost a (p0 : SRT.plan) (final : ICR.anchor) run =
  assert_that a.reanchor_done_ms (gt (module Float_ord) p0.open_t_ms);
  assert_that final.advances_to_last_blink
    (gt (module Int_ord) p0.timeline_start_advance);
  assert_that (SRT.plan reset final)
    (is_error_and_holds (equal_to no_reachable));
  (* Trigger_wait reports the continuous model's error, not the reset one. *)
  assert_that run.result (is_error_and_holds (equal_to no_confirm));
  assert_that run.presses is_empty

let replay_attempt a _ =
  let first, final = replayed_anchors a in
  (* Pre-#477 the final plan was SRT.plan on the continuous model alone. *)
  assert_that (SRT.plan tcfg final) (is_error_and_holds (equal_to no_confirm));
  let p0 =
    match SRT.plan reset first with Ok p -> p | Error e -> assert_failure e
  in
  assert_that p0.hit.advances (equal_to ~printer:string_of_int a.target_adv);
  let run = run_trigger_wait first final in
  assert_that run.bounds
    (is_some_and (equal_to ~printer:show_bounds a.final_bounds));
  match a.verdict with
  | Rescued -> check_rescued a p0 run
  | Lost_to_late_reanchor -> check_lost a p0 final run

let attempts =
  [
    {
      name = "attempt1";
      seed =
        { s0 = 0x341b3286; s1 = 0xc448874c; s2 = 0xb8754877; s3 = 0xd060cac8 }
        [@ocamlformat "disable"];
      first_anchor = { adv = 518; tick = 1.0165; pk_min = 3.04; pk_max = 3.32 };
      final_bounds = (2017, 2437);
      final_anchor = { adv = 2272; tick = 1.0199; pk_min = 0.04; pk_max = 5.29 };
      reanchor_done_ms = 2200929.2;
      target_adv = 2437;
      verdict = Rescued;
    };
    {
      name = "attempt2";
      seed =
        { s0 = 0xdb8462c5; s1 = 0x1e28ad5d; s2 = 0x6d9df91d; s3 = 0xc1366d19 }
        [@ocamlformat "disable"];
      first_anchor = { adv = 443; tick = 1.0198; pk_min = 1.44; pk_max = 1.77 };
      final_bounds = (721, 1141);
      final_anchor = { adv = 1078; tick = 1.0192; pk_min = 1.34; pk_max = 1.94 };
      reanchor_done_ms = 3266905.8;
      target_adv = 1141;
      verdict = Lost_to_late_reanchor;
    };
  ]

let () =
  run_test_tt_main
    ("final 1PK re-anchor replays (testing-12)"
    >::: List.map (fun a -> a.name >:: replay_attempt a) attempts)
