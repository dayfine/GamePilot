(* Replays console A's run 2026-11-29-01-static-rng-testing-12, attempts 1 and
   2 (shiny Latios at adv 2437 and 1141, trigger_model=continuous): both lost
   the target at the final 1PK re-anchor with "Static_rng_trigger: no target
   advance with a confirm gap both blink phase ends agree on" before #477.

   Each attempt's two 1PK re-identifications (the first anchor in the chamber
   and the final re-anchor) run on their recorded wire-log slices and lock the
   anchors the console logged. The continuous model finds no confirm from
   either final anchor (the pre-#477 failure). Attempt 2's re-anchor on the
   console also took 145 s against the 120 s lead and locked past the first
   plan's timeline start, so no model reaches adv 1141 from that anchor.

   Trigger_wait now gives the final re-anchor until 30 s before the first
   plan's cry-dialog open. Replayed on its recorded slice, cut where that
   deadline stops it, the re-anchor keeps the tightest anchor seen by then, and
   both attempts trigger their target on the reset model, their presses after
   the re-anchor ended and within clock drift of the first plan's.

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

let read_lines file =
  In_channel.with_open_text file In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter (fun l -> l <> "")

(* Static_rng.reidentify_with_bounds as the console ran it: default bounds and
   timeout, the program's 0.20 blink-depth threshold. *)
let reid_threshold = 0.20
let default_timeout_s = 300.

let replayed_anchor ?(timeout_seconds = default_timeout_s) ~name ~lines
    ~base_state ~search_min ~search_max () =
  let base = ICR.default_config ~picture ~target ~base_state in
  let cfg =
    {
      base with
      bounds = { base.bounds with search_min; search_max };
      threshold = reid_threshold;
      timeout_seconds;
    }
  in
  let log =
    match Replay.log_of_lines lines with Ok l -> l | Error e -> fail e
  in
  match Replay.run log (fun () -> ICR.run cfg) with
  | Ok a -> a
  | Error e -> fail (name ^ ": " ^ e)
  | exception Replay.Divergence e -> fail (name ^ " diverged: " ^ e)

let contains ~sub s =
  let n = String.length sub in
  let rec from i =
    i + n <= String.length s && (String.sub s i n = sub || from (i + 1))
  in
  from 0

(* A wire-log line's own timestamp, its last field. *)
let line_t_ms line =
  let key = {|"t_ms":|} in
  let rec last_key i =
    if i < 0 then fail ("no t_ms in " ^ line)
    else if String.sub line i (String.length key) = key then
      i + String.length key
    else last_key (i - 1)
  in
  let k = last_key (String.length line - String.length key) in
  float_of_string (String.sub line k (String.rindex line '}' - k))

let is_client_line line = String.starts_with ~prefix:{|{"dir":"in"|} line

let is_frame_line line =
  (not (is_client_line line)) && contains ~sub:{|"method":"frame"|} line

(* A frame's own t_ms, the program's clock (its line is logged a millisecond
   or two later). *)
let frame_t_ms line =
  let key = {|"seq":|} in
  let rec find i =
    if i + String.length key > String.length line then fail ("no seq in " ^ line)
    else if String.sub line i (String.length key) = key then i
    else find (i + 1)
  in
  let after_seq = find 0 in
  let t = String.index_from line after_seq 't' in
  let k = t + String.length {|t_ms":|} in
  float_of_string (String.sub line k (String.index_from line k '}' - k))

(* When the re-anchor's watch started: its first frame after the subscribe. *)
let reanchor_start_ms lines =
  match List.find_opt is_frame_line lines with
  | Some l -> frame_t_ms l
  | None -> fail "no frame in the slice"

let unsubscribe_lines ~id ~t_ms =
  [
    Printf.sprintf
      {|{"dir":"in","msg":{"id":%d,"jsonrpc":"2.0","method":"unsubscribe","params":{"ids":["bdsp_eye_chamber"]}},"t_ms":%.1f}|}
      id t_ms;
    Printf.sprintf
      {|{"dir":"out","msg":{"id":%d,"jsonrpc":"2.0","result":{"unsubscribed":["bdsp_eye_chamber"]}},"t_ms":%.1f}|}
      id t_ms;
  ]

(* The slice as a re-anchor stopped after [timeout_seconds] runs it: every
   line up to the first frame at or past the deadline, then the unsubscribe the
   program sends there. Returns the lines and the time the re-anchor ended. *)
let cut_at_timeout lines ~timeout_seconds =
  let deadline_ms = reanchor_start_ms lines +. (timeout_seconds *. 1000.) in
  let rec keep acc = function
    | [] -> fail "slice ends before the re-anchor deadline"
    | l :: _ when is_frame_line l && frame_t_ms l >= deadline_ms ->
        (List.rev (l :: acc), line_t_ms l)
    | l :: rest -> keep (l :: acc) rest
  in
  let kept, end_ms = keep [] lines in
  let id = List.length (List.filter is_client_line kept) + 1 in
  (kept @ unsubscribe_lines ~id ~t_ms:end_ms, end_ms)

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

(* Runs [f] on the clock [t], moved 500 ms per await, recording each
   submit_at's start time. *)
let with_clock ~t ~presses f =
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

(* What the console's own final re-anchor, run to its end, left the attempt. *)
type console_outcome =
  | Reaches_target
      (** The console's final anchor still reaches the first plan's timeline
          start, so the reset model triggers the target (#477). *)
  | Lost_to_late_reanchor
      (** The console's final re-anchor ran past the first plan's cry-dialog
          open: its anchor is beyond the timeline start, so no model reaches
          the target from it. *)

type attempt = {
  name : string;
  seed : Bdsp_rng.Xorshift128.state;
  first_line : string;  (** The console's "Anchor locked at" line. *)
  final_bounds : int * int;  (** The console's final re-anchor window. *)
  final_line : string;  (** The console's "Final 1PK anchor locked at" line. *)
  reanchor_done_ms : float;
      (** Daemon time of the console's final re-anchor's unsubscribe reply. *)
  console_outcome : console_outcome;
  bounded_line : string;
      (** The final anchor the re-anchor keeps when stopped at its deadline. *)
  target_adv : int;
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
    replayed_anchor ~name:(a.name ^ " first")
      ~lines:(read_lines (fixture a "first"))
      ~base_state:a.seed ~search_min:50 ~search_max:10_000 ()
  in
  check
    (a.name ^ " first anchor as on the console")
    (anchor_line first = a.first_line);
  let search_min, search_max = a.final_bounds in
  let final =
    replayed_anchor ~name:(a.name ^ " final")
      ~lines:(read_lines (fixture a "final"))
      ~base_state:a.seed ~search_min ~search_max ()
  in
  check
    (a.name ^ " final anchor as on the console")
    (anchor_line final = a.final_line);
  (first, final)

type trigger_run = {
  result : (SRT.outcome, string) result;
  logs : string list;
  presses : float list;
  bounds : (int * int) option;
  reanchor_end_ms : float option;
}

(* Trigger_wait from the first anchor, its final re-anchor answered by
   [reidentify] (which returns the anchor and when the re-anchor ended). *)
let run_trigger_wait first reidentify =
  let t = ref first.ICR.anchor_time_ms in
  let bounds = ref None in
  let reanchor_end_ms = ref None in
  let presses = ref [] in
  let logs = ref [] in
  let result =
    with_clock ~t ~presses (fun () ->
        TW.run ~picture
          ~log:(fun l -> logs := l :: !logs)
          ~wall_now_ms:(fun () -> 0)
          ~on_phase:(fun ~phase:_ ?target:_ ?countdowns:_ () -> ())
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:(fun ~search_min ~search_max ~timeout_seconds ->
            bounds := Some (search_min, search_max);
            let anchor, end_ms =
              reidentify ~search_min ~search_max ~timeout_seconds
            in
            reanchor_end_ms := Some end_ms;
            t := Float.max !t end_ms;
            Ok anchor)
          tcfg first)
  in
  {
    result;
    logs = !logs;
    presses = !presses;
    bounds = !bounds;
    reanchor_end_ms = !reanchor_end_ms;
  }

(* The final re-anchor replayed on its recorded slice, stopped where
   Trigger_wait's deadline stops it. *)
let bounded_reanchor a ~search_min ~search_max ~timeout_seconds =
  let lines, end_ms =
    cut_at_timeout (read_lines (fixture a "final")) ~timeout_seconds
  in
  let anchor =
    replayed_anchor ~timeout_seconds ~name:(a.name ^ " bounded final") ~lines
      ~base_state:a.seed ~search_min ~search_max ()
  in
  (anchor, end_ms)

let check_lost a (p0 : SRT.plan) first (final : ICR.anchor) =
  check
    (a.name ^ " console's final re-anchor ended after the planned open")
    (a.reanchor_done_ms > p0.open_t_ms
    && final.advances_to_last_blink > p0.timeline_start_advance);
  check
    (a.name ^ " no model reaches a target from the console's final anchor")
    (SRT.plan reset final = Error no_reachable);
  let run =
    run_trigger_wait first (fun ~search_min:_ ~search_max:_ ~timeout_seconds:_ ->
        (final, a.reanchor_done_ms))
  in
  check
    (a.name ^ " from it the attempt fails on the reset model's error")
    (run.result = Error no_reachable && run.presses = [])

let check_rescued a (p0 : SRT.plan) run =
  let outcome = match run.result with Ok o -> o | Error e -> fail e in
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
       run.logs);
  let end_ms = Option.get run.reanchor_end_ms in
  Printf.printf
    "%s: re-anchor done at %.1f ms (console %.1f ms), first plan's open at \
     %.1f ms; open at %.1f ms, confirm at %.1f ms (first plan's confirm %.1f \
     ms)\n"
    a.name end_ms a.reanchor_done_ms p0.open_t_ms p.open_t_ms p.confirm_t_ms
    p0.confirm_t_ms;
  check
    (a.name ^ " re-anchor ended 30 s before the first plan's open")
    (end_ms <= p0.open_t_ms -. 29_000.);
  check
    (a.name ^ " presses open then confirm, after the re-anchor ended")
    (List.rev run.presses = [ p.open_t_ms; p.confirm_t_ms ]
    && p.open_t_ms > end_ms
    && p.confirm_t_ms > p.open_t_ms);
  check
    (a.name ^ " confirm within clock drift of the first plan's")
    (Float.abs (p.confirm_t_ms -. p0.confirm_t_ms) <= max_drift_ms)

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
  (match a.console_outcome with
  | Reaches_target -> ()
  | Lost_to_late_reanchor -> check_lost a p0 first final);
  let bounded = ref None in
  let run =
    run_trigger_wait first (fun ~search_min ~search_max ~timeout_seconds ->
        let anchor, end_ms =
          bounded_reanchor a ~search_min ~search_max ~timeout_seconds
        in
        bounded := Some anchor;
        (anchor, end_ms))
  in
  check
    (a.name ^ " final re-anchor searched the console's window")
    (run.bounds = Some a.final_bounds);
  check
    (a.name ^ " bounded re-anchor keeps the tightest anchor by its deadline")
    (Option.map anchor_line !bounded = Some a.bounded_line);
  check_rescued a p0 run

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
        console_outcome = Reaches_target;
        bounded_line = "adv=2272 (tick=1.0199s, pk_phase=[0.04..5.29]s)";
        target_adv = 2437;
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
        console_outcome = Lost_to_late_reanchor;
        bounded_line = "adv=1002 (tick=1.0203s, pk_phase=[3.71..5.40]s)";
        target_adv = 1141;
      };
    ]
