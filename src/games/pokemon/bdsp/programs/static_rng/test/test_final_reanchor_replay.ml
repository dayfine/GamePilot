(* Replays the final 1PK re-anchors that lost console A's shiny Latios on
   2026-11-29: run static-rng-testing-12, attempts 1 and 2 (adv 2437 and 1141,
   trigger_model=continuous), and static-rng-testing-13, attempt 1 (adv 3135,
   trigger_model=reset).

   Each attempt's two 1PK re-identifications (the first anchor in the chamber
   and the final re-anchor) run on their recorded wire-log slices and lock the
   anchors the console logged. Testing-12 attempt 1's final anchor had no
   continuous confirm (the pre-#477 failure), which the reset fallback now
   triggers from. The other two re-anchors watched past the first plan's
   cry-dialog open (145 s and 160 s against the 120 s lead then) and locked
   past its timeline start, where no model reaches the target.

   Trigger_wait now starts the final re-anchor 240 s before the first plan's
   open and gives it until 30 s before. The recorded slices start where the
   console's re-anchors started, 120 s before the open, so the replay shows the
   deadline, not the earlier start: each slice, cut at the first frame past the
   deadline, keeps the tightest anchor seen by then, searched in the fix's
   window. Testing-12's two attempts then trigger their targets on the reset
   model, presses after the re-anchor ended and within clock drift of the
   first plan's; testing-13's slice locks no anchor by the deadline, so that
   attempt fails without a press.

   Re-record: python3 dev/replay_fixtures/cut_wire_slice.py <run>/wire.jsonl
   FIRST-LAST | gzip -9n, FIRST the line of the re-identification's
   bdsp_eye_chamber subscribe and LAST the reply to its unsubscribe
   (testing-12: attempt 1 14895-17406 and 63103-66288, attempt 2 77994-81210
   and 94064-98442; testing-13: attempt 1 11061-13603 and 81918-86726), to
   <run>_<attempt>_<first|final>.wire.jsonl.gz. *)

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
   timeout, the program's 0.20 blink-depth threshold. *)
let reid_threshold = 0.20

let read_lines file =
  In_channel.with_open_text file In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter (fun l -> l <> "")

let replayed_reid ?timeout_seconds ~name ~lines ~base_state ~search_min
    ~search_max () =
  let base = ICR.default_config ~picture ~target ~base_state in
  let cfg =
    {
      base with
      bounds = { base.bounds with search_min; search_max };
      threshold = reid_threshold;
      timeout_seconds =
        Option.value timeout_seconds ~default:base.timeout_seconds;
    }
  in
  let log =
    match Replay.log_of_lines lines with
    | Ok l -> l
    | Error e -> assert_failure e
  in
  match Replay.run log (fun () -> ICR.run cfg) with
  | result -> result
  | exception Replay.Divergence e -> assert_failure (name ^ " diverged: " ^ e)

let replayed_anchor ~name ~lines ~base_state ~search_min ~search_max =
  match replayed_reid ~name ~lines ~base_state ~search_min ~search_max () with
  | Ok a -> a
  | Error e -> assert_failure (name ^ ": " ^ e)

(* A frame line's own t_ms, the program's clock (the line is logged a
   millisecond or two later): the field after its "seq". *)
let frame_t_ms line =
  let seq = {|"seq":|} and key = {|"t_ms":|} in
  let rec find sub i =
    if i + String.length sub > String.length line then
      assert_failure ("no " ^ sub ^ " in " ^ line)
    else if String.sub line i (String.length sub) = sub then i
    else find sub (i + 1)
  in
  let k = find key (find seq 0) + String.length key in
  float_of_string (String.sub line k (String.index_from line k '}' - k))

let is_client_line = String.starts_with ~prefix:{|{"dir":"in"|}

let is_frame_line line =
  (not (is_client_line line))
  && String.starts_with
       ~prefix:{|{"dir":"out","msg":{"jsonrpc":"2.0","method":"frame"|} line

let unsubscribe_lines ~id ~t_ms =
  [
    Printf.sprintf
      {|{"dir":"in","msg":{"id":%d,"jsonrpc":"2.0","method":"unsubscribe","params":{"ids":["bdsp_eye_chamber"]}},"t_ms":%.1f}|}
      id t_ms;
    Printf.sprintf
      {|{"dir":"out","msg":{"id":%d,"jsonrpc":"2.0","result":{"unsubscribed":["bdsp_eye_chamber"]}},"t_ms":%.1f}|}
      id t_ms;
  ]

(* The slice as a re-anchor stopped at [deadline_ms] reads it: every line up
   to the first frame at or past the deadline, then the unsubscribe the program
   sends there. With no frame that late, the whole slice: the re-anchor ended
   on its own first. Returns the lines and the time the re-anchor ended. *)
let cut_at_deadline lines ~deadline_ms =
  let rec keep acc = function
    | [] -> None
    | l :: _ when is_frame_line l && frame_t_ms l >= deadline_ms ->
        Some (List.rev (l :: acc), frame_t_ms l)
    | l :: rest -> keep (l :: acc) rest
  in
  match keep [] lines with
  | None -> (lines, frame_t_ms (List.find is_frame_line (List.rev lines)))
  | Some (kept, end_ms) ->
      let id = List.length (List.filter is_client_line kept) + 1 in
      (kept @ unsubscribe_lines ~id ~t_ms:end_ms, end_ms)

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

(* bdsp.static_rng target=latios shiny=any delay_ms=200 advance_offset=+0, on
   the attempt's trigger_model. *)
let tcfg_for model : SRT.config =
  let latios = Option.get (Bdsp_rng.Static_targets.find "latios") in
  let base =
    SRT.default_config ~target:latios
      ~accept:(Bdsp_static_rng.Static_rng_options.accept_pokemon Any)
  in
  { base with aim_offset_ms = 200.; trigger_model = model }

(* What the console's own final anchor, from a re-anchor run to its end, left
   the attempt. *)
type console_final =
  | No_continuous_confirm
      (** It still reaches the first plan's timeline start, but has no
          continuous confirm: the reset fallback (#477) triggers the target. *)
  | Locked_past_timeline_start of (int, string) result
      (** The re-anchor ran past the first plan's cry-dialog open: its anchor is
          beyond the timeline start, so no model reaches the target. The reset
          model's next target from it, as the console planned, or its error. *)

(* What the recorded final re-anchor, stopped at Trigger_wait's deadline, does
   for the attempt. *)
type with_fix =
  | Rescued of logged_anchor
      (** It keeps this anchor, and the reset model triggers the target. *)
  | Needs_the_earlier_start
      (** It locks no anchor by the deadline: the console's re-anchor, started
          120 s before the open, needed longer. Started 240 s before, as now, it
          ends before the deadline; the slice cannot show which anchor. *)

type attempt = {
  name : string;  (** The fixtures' prefix: run and attempt. *)
  model : model;  (** The run's trigger_model. *)
  seed : Bdsp_rng.Xorshift128.state;
  first_anchor : logged_anchor;  (** The console's "Anchor locked at" line. *)
  console_bounds : int * int;  (** The console's final re-anchor window. *)
  final_anchor : logged_anchor;
      (** The console's "Final 1PK anchor locked at" line. *)
  reanchor_done_ms : float;
      (** Daemon time of the console's final re-anchor's unsubscribe reply. *)
  console_final : console_final;
  bounds : int * int;  (** Trigger_wait's final re-anchor window now. *)
  with_fix : with_fix;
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

(* Trigger_wait's deadline for the final re-anchor, before the first plan's
   open, and how late the frame that stops it may come. *)
let reanchor_margin_ms = 30_000.
let frame_slack_ms = 100.
let reset = tcfg_for Reset
let fixture a which = Printf.sprintf "%s_%s.wire.jsonl" a.name which

let replayed_anchors a =
  let first =
    replayed_anchor ~name:(a.name ^ " first")
      ~lines:(read_lines (fixture a "first"))
      ~base_state:a.seed ~search_min:50 ~search_max:10_000
  in
  assert_that first (is_logged_anchor a.first_anchor);
  let search_min, search_max = a.console_bounds in
  let final =
    replayed_anchor ~name:(a.name ^ " final")
      ~lines:(read_lines (fixture a "final"))
      ~base_state:a.seed ~search_min ~search_max
  in
  assert_that final (is_logged_anchor a.final_anchor);
  (first, final)

let check_console_final a (p0 : SRT.plan) (final : ICR.anchor) =
  match a.console_final with
  | No_continuous_confirm ->
      (* Pre-#477 the final plan was SRT.plan on the continuous model alone. *)
      assert_that
        (SRT.plan (tcfg_for a.model) final)
        (is_error_and_holds (equal_to no_confirm))
  | Locked_past_timeline_start next ->
      assert_that a.reanchor_done_ms (gt (module Float_ord) p0.open_t_ms);
      assert_that final.advances_to_last_blink
        (gt (module Int_ord) p0.timeline_start_advance);
      assert_that
        (Result.map
           (fun (p : SRT.plan) -> p.hit.advances)
           (SRT.plan reset final))
        (equal_to next)

type trigger_run = {
  result : (SRT.outcome, string) result;
  logs : string list;
  presses : float list;
  bounds : (int * int) option;
  reanchor : (ICR.anchor * float) option;
      (** The final anchor and when the re-anchor ended. *)
}

(* The final re-anchor replayed on its recorded slice in Trigger_wait's window,
   stopped where its deadline ([timeout_seconds] from now) stops it. *)
let slice_start_ms lines = frame_t_ms (List.find is_frame_line lines)

let bounded_reanchor a ~now_ms ~search_min ~search_max ~timeout_seconds =
  let lines = read_lines (fixture a "final") in
  let deadline_ms = now_ms +. (timeout_seconds *. 1000.) in
  let start_ms = slice_start_ms lines in
  let lines, end_ms = cut_at_deadline lines ~deadline_ms in
  let result =
    replayed_reid
      ~timeout_seconds:((deadline_ms -. start_ms) /. 1000.)
      ~name:(a.name ^ " bounded final")
      ~lines ~base_state:a.seed ~search_min ~search_max ()
  in
  (result, end_ms)

(* Trigger_wait from the first anchor, the final re-anchor answered by its
   bounded replay; the clock moves on to where that re-anchor ended. *)
let run_trigger_wait a first =
  let t = ref first.ICR.anchor_time_ms in
  let bounds = ref None in
  let reanchor = ref None in
  let presses = ref [] in
  let logs = ref [] in
  let reidentify ~search_min ~search_max ~timeout_seconds =
    bounds := Some (search_min, search_max);
    let result, end_ms =
      bounded_reanchor a ~now_ms:!t ~search_min ~search_max ~timeout_seconds
    in
    Result.iter (fun anchor -> reanchor := Some (anchor, end_ms)) result;
    t := Float.max !t end_ms;
    result
  in
  let result =
    Fake_trigger_clock.run ~presses ~t (fun () ->
        TW.run ~picture
          ~log:(fun l -> logs := l :: !logs)
          ~wall_now_ms:(fun () -> 0)
          ~on_phase:(fun ~phase:_ ?target:_ ?countdowns:_ () -> ())
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:reidentify (tcfg_for a.model) first)
  in
  {
    result;
    logs = !logs;
    presses = List.rev !presses;
    bounds = !bounds;
    reanchor = !reanchor;
  }

let ms = Printf.sprintf "%.1f ms"
let show_bounds (lo, hi) = Printf.sprintf "[%d..%d]" lo hi

let check_fallback_logged a run =
  let fallback_line =
    Printf.sprintf
      "No continuous confirm from the final anchor (%s); triggering adv=%d on \
       the reset model."
      no_confirm a.target_adv
  in
  assert_that
    (List.filter (String.equal fallback_line) run.logs)
    (one (equal_to fallback_line))

let check_rescued a (p0 : SRT.plan) bounded_anchor run =
  let p =
    match run.result with Ok o -> o.SRT.plan | Error e -> assert_failure e
  in
  let anchor, end_ms =
    match run.reanchor with
    | Some r -> r
    | None -> assert_failure "no final re-anchor"
  in
  assert_that anchor (is_logged_anchor bounded_anchor);
  assert_that end_ms
    (le
       (module Float_ord)
       (p0.open_t_ms -. reanchor_margin_ms +. frame_slack_ms));
  assert_that p.model (equal_to ~printer:show_model Reset);
  assert_that p.hit.advances (equal_to ~printer:string_of_int a.target_adv);
  assert_that p.timeline_start_advance
    (equal_to ~printer:string_of_int p0.timeline_start_advance);
  if a.model = Continuous then check_fallback_logged a run;
  assert_that run.presses
    (elements_are [ equal_to ~printer:ms p.open_t_ms; equal_to p.confirm_t_ms ]);
  assert_that p.open_t_ms (gt (module Float_ord) end_ms);
  assert_that p.confirm_t_ms (float_equal ~epsilon:max_drift_ms p0.confirm_t_ms)

(* The fix's final re-anchor runs from [reanchor_lead_ms] to
   [reanchor_margin_ms] before the first plan's open. *)
let reanchor_lead_ms = 240_000.

let check_needs_earlier_start a run =
  assert_that run.result
    (is_error_and_holds (contains_substring "timed out after 90.0 s"));
  assert_that run.presses is_empty;
  let console_ms =
    a.reanchor_done_ms -. slice_start_ms (read_lines (fixture a "final"))
  in
  assert_that console_ms
    (lt (module Float_ord) (reanchor_lead_ms -. reanchor_margin_ms))

let replay_attempt a _ =
  let first, final = replayed_anchors a in
  let p0 =
    match SRT.plan reset first with Ok p -> p | Error e -> assert_failure e
  in
  assert_that p0.hit.advances (equal_to ~printer:string_of_int a.target_adv);
  check_console_final a p0 final;
  let run = run_trigger_wait a first in
  assert_that run.bounds (is_some_and (equal_to ~printer:show_bounds a.bounds));
  match a.with_fix with
  | Rescued bounded_anchor -> check_rescued a p0 bounded_anchor run
  | Needs_the_earlier_start -> check_needs_earlier_start a run

let attempts =
  [
    {
      name = "testing12_attempt1";
      model = Continuous;
      seed =
        { s0 = 0x341b3286; s1 = 0xc448874c; s2 = 0xb8754877; s3 = 0xd060cac8 }
        [@ocamlformat "disable"];
      first_anchor = { adv = 518; tick = 1.0165; pk_min = 3.04; pk_max = 3.32 };
      console_bounds = (2017, 2437);
      final_anchor = { adv = 2272; tick = 1.0199; pk_min = 0.04; pk_max = 5.29 };
      reanchor_done_ms = 2200929.2;
      console_final = No_continuous_confirm;
      bounds = (1839, 2437);
      with_fix =
        Rescued { adv = 2272; tick = 1.0199; pk_min = 0.04; pk_max = 5.29 };
      target_adv = 2437;
    };
    {
      name = "testing12_attempt2";
      model = Continuous;
      seed =
        { s0 = 0xdb8462c5; s1 = 0x1e28ad5d; s2 = 0x6d9df91d; s3 = 0xc1366d19 }
        [@ocamlformat "disable"];
      first_anchor = { adv = 443; tick = 1.0198; pk_min = 1.44; pk_max = 1.77 };
      console_bounds = (721, 1141);
      final_anchor = { adv = 1078; tick = 1.0192; pk_min = 1.34; pk_max = 1.94 };
      reanchor_done_ms = 3266905.8;
      console_final = Locked_past_timeline_start (Error no_reachable);
      bounds = (545, 1141);
      with_fix =
        Rescued { adv = 1002; tick = 1.0203; pk_min = 3.71; pk_max = 5.40 };
      target_adv = 1141;
    };
    {
      name = "testing13_attempt1";
      model = Reset;
      seed =
        { s0 = 0x1b6073ea; s1 = 0x3c2daa19; s2 = 0xa32bcf96; s3 = 0x35739c86 }
        [@ocamlformat "disable"];
      first_anchor = { adv = 389; tick = 1.0195; pk_min = 1.39; pk_max = 3.33 };
      console_bounds = (2715, 3135);
      final_anchor = { adv = 3094; tick = 1.0169; pk_min = 4.07; pk_max = 4.65 };
      reanchor_done_ms = 2879540.8;
      console_final = Locked_past_timeline_start (Ok 4604);
      bounds = (2545, 3135);
      with_fix = Needs_the_earlier_start;
      target_adv = 3135;
    };
  ]

let () =
  run_test_tt_main
    ("final 1PK re-anchor replays (testing-12, testing-13)"
    >::: List.map (fun a -> a.name >:: replay_attempt a) attempts)
