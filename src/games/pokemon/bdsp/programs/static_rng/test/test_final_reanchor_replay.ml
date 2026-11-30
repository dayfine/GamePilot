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

module SRT = Bdsp_blink_rng.Static_rng_trigger
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module TW = Bdsp_static_rng.Trigger_wait

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label ok = if ok then print_endline ("ok " ^ label) else fail label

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
    match Replay.log_of_file file with Ok l -> l | Error e -> fail e
  in
  match Replay.run log (fun () -> ICR.run cfg) with
  | Ok a -> a
  | Error e -> fail (file ^ ": " ^ e)
  | exception Replay.Divergence e -> fail (file ^ " diverged: " ^ e)

(* What the console's log line printed for a locked anchor. *)
let anchor_line (a : ICR.anchor) =
  Printf.sprintf "adv=%d (tick=%.4fs, pk_phase=[%.2f..%.2f]s)"
    a.advances_to_last_blink a.fitted_tick_seconds
    a.next_pokemon_blink_min_seconds a.next_pokemon_blink_max_seconds

(* bdsp.static_rng target=latios shiny=any delay_ms=200 advance_offset=+0
   trigger_model=continuous. *)
let tcfg : SRT.config =
  let latios = Option.get (Bdsp_rng.Static_targets.find "latios") in
  let base =
    SRT.default_config ~target:latios
      ~accept:(Bdsp_static_rng.Static_rng_options.accept_pokemon Any)
  in
  { base with aim_offset_ms = 200.; trigger_model = Continuous }

let done_at t_ms : Wire.batch_done = { batch_id = "b"; seq = 0; t_ms }

(* Runs [f] on a clock that starts at [t0] and moves 500 ms per await,
   recording each submit_at's start time. *)
let with_clock ~t0 ~presses f =
  let t = ref t0 in
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let reply (v : a) =
            Some
              (fun (k : (a, _) Effect.Deep.continuation) ->
                Effect.Deep.continue k v)
          in
          match eff with
          | Effects.Now -> reply (Float.add !t 0.)
          | Effects.Await (pred, timeout_ms) ->
              t := !t +. float_of_int timeout_ms;
              let frame : Wire.frame = { seq = 0; t_ms = !t; probes = [] } in
              reply
                (if pred frame then Effects.Holds frame else Effects.Timeout)
          | Effects.Subscribe specs ->
              reply (List.map (fun (p : Wire.probe_spec) -> p.id) specs)
          | Effects.Unsubscribe ids -> reply ids
          | Effects.Renew_lease _ -> reply ()
          | Effects.Show_log _ -> reply ()
          | Effects.Submit _ -> reply (done_at !t)
          | Effects.Submit_at (at, _) ->
              presses := at :: !presses;
              t := Float.max !t at;
              reply (done_at !t)
          | _ -> None);
    }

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
  first_line : string;  (** The console's "Anchor locked at" line. *)
  final_bounds : int * int;  (** The console's final re-anchor window. *)
  final_line : string;  (** The console's "Final 1PK anchor locked at" line. *)
  reanchor_done_ms : float;
      (** Daemon time of the final re-anchor's unsubscribe reply. *)
  target_adv : int;
  verdict : verdict;
}

let no_confirm =
  "Static_rng_trigger: no target advance with a confirm gap both blink phase \
   ends agree on"

(* How far the final plan's confirm may sit from the first plan's: the clock
   drift the final re-anchor removes (testing-12 attempt 1: tick 1.0165 s at
   the first anchor, 1.0199 s at the final one, 27 minutes apart, moved the
   confirm 10.0 s). *)
let max_drift_ms = 15_000.
let reset = { tcfg with trigger_model = Reset }

let replayed_anchors a =
  let fixture which =
    Printf.sprintf "testing12_%s_%s.wire.jsonl" a.name which
  in
  let first =
    replayed_anchor ~file:(fixture "first") ~base_state:a.seed ~search_min:50
      ~search_max:10_000
  in
  check
    (a.name ^ " first anchor as on the console")
    (anchor_line first = a.first_line);
  let search_min, search_max = a.final_bounds in
  let final =
    replayed_anchor ~file:(fixture "final") ~base_state:a.seed ~search_min
      ~search_max
  in
  check
    (a.name ^ " final anchor as on the console")
    (anchor_line final = a.final_line);
  (first, final)

(* Trigger_wait from the first anchor, the final re-anchor answered with the
   replayed one: its result, log lines, submit_at times and re-anchor window. *)
let run_trigger_wait first final =
  let bounds = ref None in
  let presses = ref [] in
  let logs = ref [] in
  let result =
    with_clock ~t0:first.ICR.anchor_time_ms ~presses (fun () ->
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
  (result, !logs, !presses, !bounds)

let check_rescued a (p0 : SRT.plan) result logs presses =
  let outcome = match result with Ok o -> o | Error e -> fail e in
  let p = outcome.SRT.plan in
  check
    (a.name ^ " triggers the planned advance on the reset model")
    (p.model = Reset
    && p.hit.advances = a.target_adv
    && p.timeline_start_advance = p0.timeline_start_advance);
  check
    (a.name ^ " logs the reset fallback")
    (List.mem
       (Printf.sprintf
          "No continuous confirm from the final anchor (%s); triggering adv=%d \
           on the reset model."
          no_confirm a.target_adv)
       logs);
  Printf.printf
    "%s: re-anchor done at %.1f ms, open at %.1f ms, confirm at %.1f ms (first \
     plan's confirm %.1f ms)\n"
    a.name a.reanchor_done_ms p.open_t_ms p.confirm_t_ms p0.confirm_t_ms;
  check
    (a.name ^ " presses open then confirm, after the re-anchor ended")
    (List.rev presses = [ p.open_t_ms; p.confirm_t_ms ]
    && p.open_t_ms > a.reanchor_done_ms
    && p.confirm_t_ms > p.open_t_ms);
  check
    (a.name ^ " confirm within clock drift of the first plan's")
    (Float.abs (p.confirm_t_ms -. p0.confirm_t_ms) <= max_drift_ms)

let check_lost a (p0 : SRT.plan) (final : ICR.anchor) result presses =
  check
    (a.name ^ " final re-anchor ended after the planned open")
    (a.reanchor_done_ms > p0.open_t_ms
    && final.advances_to_last_blink > p0.timeline_start_advance);
  check
    (a.name ^ " no model reaches a target from the final anchor")
    (SRT.plan reset final
   = Error "Static_rng_trigger: no reachable target advance in search range");
  (* Trigger_wait reports the continuous model's error, not the reset one. *)
  check
    (a.name ^ " attempt fails without pressing")
    (result = Error no_confirm && presses = [])

let replay_attempt a =
  let first, final = replayed_anchors a in
  (* Pre-#477 the final plan was SRT.plan on the continuous model alone. *)
  check
    (a.name ^ " continuous model finds no confirm from the final anchor")
    (SRT.plan tcfg final = Error no_confirm);
  let p0 = match SRT.plan reset first with Ok p -> p | Error e -> fail e in
  check
    (a.name ^ " first plan is the console's target")
    (p0.hit.advances = a.target_adv);
  let result, logs, presses, bounds = run_trigger_wait first final in
  check
    (a.name ^ " final re-anchor searched the console's window")
    (bounds = Some a.final_bounds);
  match a.verdict with
  | Rescued -> check_rescued a p0 result logs presses
  | Lost_to_late_reanchor -> check_lost a p0 final result presses

let () =
  List.iter replay_attempt
    [
      {
        name = "attempt1";
        seed =
          { s0 = 0x341b3286; s1 = 0xc448874c; s2 = 0xb8754877; s3 = 0xd060cac8 }
          [@ocamlformat "disable"];
        first_line = "adv=518 (tick=1.0165s, pk_phase=[3.04..3.32]s)";
        final_bounds = (2017, 2437);
        final_line = "adv=2272 (tick=1.0199s, pk_phase=[0.04..5.29]s)";
        reanchor_done_ms = 2200929.2;
        target_adv = 2437;
        verdict = Rescued;
      };
      {
        name = "attempt2";
        seed =
          { s0 = 0xdb8462c5; s1 = 0x1e28ad5d; s2 = 0x6d9df91d; s3 = 0xc1366d19 }
          [@ocamlformat "disable"];
        first_line = "adv=443 (tick=1.0198s, pk_phase=[1.44..1.77]s)";
        final_bounds = (721, 1141);
        final_line = "adv=1078 (tick=1.0192s, pk_phase=[1.34..1.94]s)";
        reanchor_done_ms = 3266905.8;
        target_adv = 1141;
        verdict = Lost_to_late_reanchor;
      };
    ]
