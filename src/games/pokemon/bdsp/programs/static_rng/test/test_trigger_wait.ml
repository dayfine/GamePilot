(* The watch-page counters of Trigger_wait across a final 1PK re-anchor: a fake
   clock (500 ms per wait) and a fake wall clock stand in for the daemon, the
   first plan is far enough to be re-anchored, and every on_phase update is
   recorded as (phase, [(label, remaining_ms)]). Then, with
   [trigger_model=continuous] on an anchor the continuous model finds no confirm
   from, the late refinement (no blinks to see here) watches until 3 s before
   the open and the final re-anchor triggers on the reset model's plan. *)

module SRT = Bdsp_blink_rng.Static_rng_trigger
module X = Bdsp_rng.Xorshift128

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label ok = if not ok then fail label
let wall_ms = 1_800_000_000_000

let anchor : Bdsp_blink_rng.In_chamber_reidentifier.anchor =
  {
    base_state =
      { s0 = 0xe542bd86; s1 = 0x6ba2844b; s2 = 0x71f1cfa2; s3 = 0x9185f7bb }
      [@ocamlformat "disable"];
    anchor_time_ms = 50_000.0;
    advances_to_first_blink = 575;
    advances_to_last_blink = 650;
    next_pokemon_blink_min_seconds = 0.0;
    next_pokemon_blink_max_seconds = 0.42;
    fitted_tick_seconds = 1.015;
    gaps = [];
  }

let tcfg =
  SRT.default_config
    ~target:(Option.get (Bdsp_rng.Static_targets.find "kyogre"))
    ~accept:(fun p -> p.shiny <> Bdsp_rng.Static_encounter.Not_shiny)

let with_clock = Fake_trigger_clock.with_clock

(* A final re-anchor that locks [anchor2] at once, then runs the late
   refinement on a watch that sees no blinks (the fake clock's frames carry no
   probes). *)
let locks anchor2 ~search_min:_ ~search_max:_ ~timeout_seconds:_ after_lock =
  after_lock anchor2
    (Bdsp_blink_rng.In_chamber_watch.make ~target_id:"bdsp_eye_chamber"
       ~threshold:0.20 ~lease_renew_seconds:30.)

module TW = Bdsp_static_rng.Trigger_wait
module WF = Bdsp_static_rng.Static_rng_workflow

(* What a counter update shows: the phase and each countdown's label and
   remaining milliseconds (the wall clock is fixed, so until_ms must agree). *)
type update = string * (string * int) list

let record updates ~phase ?target:_ ?(countdowns = []) () =
  List.iter
    (fun (c : WF.countdown) ->
      if c.until_ms <> wall_ms + c.remaining_ms then fail "until_ms off")
    countdowns;
  updates :=
    ( phase,
      List.map (fun (c : WF.countdown) -> (c.label, c.remaining_ms)) countdowns
    )
    :: !updates

let reanchor_lead_ms = 240_000.

let () =
  let p0 =
    match SRT.plan tcfg (SRT.Chamber_1pk anchor) with
    | Ok p -> p
    | Error e -> fail e
  in
  let reanchor_stop = p0.open_t_ms -. reanchor_lead_ms in
  let start = anchor.anchor_time_ms in
  (* The wait ends on the first 500 ms tick at or after the re-anchor start. *)
  let reanchor_now =
    start +. (Float.ceil ((reanchor_stop -. start) /. 500.) *. 500.)
  in
  let updates : update list ref = ref [] in
  let anchor2 =
    { anchor with anchor_time_ms = anchor.anchor_time_ms +. 7_000. }
  in
  let p2 =
    match SRT.plan tcfg (SRT.Chamber_1pk anchor2) with
    | Ok p -> p
    | Error e -> fail e
  in
  let result =
    with_clock ~t0:start (fun () ->
        TW.run
          ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. }
          ~log:(fun _ -> ())
          ~wall_now_ms:(fun () -> wall_ms)
          ~on_phase:(record updates)
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:(locks anchor2) tcfg anchor)
  in
  (match result with Ok _ -> () | Error e -> fail e);
  let ms f = int_of_float f in
  let waiting = Printf.sprintf "Waiting (adv=%d)" p0.hit.advances in
  let expected_first =
    ( waiting,
      [
        ("Re-anchor in", ms (reanchor_stop -. start));
        ("Encounter (est.)", ms (p0.open_t_ms -. start));
      ] )
  in
  let updates = List.rev !updates in
  match updates with
  | first :: (reanchor, [ ("Encounter (est.)", est) ]) :: final :: _ ->
      check "waiting shows re-anchor and estimated encounter"
        (first = expected_first);
      check "re-anchor keeps the estimate, from the first plan"
        (reanchor = "Final 1PK re-anchor"
        && est = ms (p0.open_t_ms -. reanchor_now));
      let phase, countdowns = final in
      check "final plan counts down to its own trigger"
        (phase = Printf.sprintf "Waiting (adv=%d)" p2.hit.advances
        && List.map fst countdowns = [ "Encounter" ]
        && List.map snd countdowns = [ ms (p2.open_t_ms -. reanchor_now) ])
  | _ -> fail "expected waiting, re-anchor, final waiting updates"

(* Continuous finds no confirm from either anchor (both ends of the blink-phase
   window never agree on this seed), so the run waits on the reset plan and,
   at the final re-anchor, triggers on it instead of failing the attempt. *)
let () =
  let continuous = { tcfg with trigger_model = Continuous } in
  let reset = { tcfg with trigger_model = Reset } in
  let anchor2 =
    { anchor with anchor_time_ms = anchor.anchor_time_ms +. 7_000. }
  in
  (match SRT.plan continuous (SRT.Chamber_1pk anchor2) with
  | Ok _ -> fail "continuous should find no confirm from the final anchor"
  | Error _ -> ());
  let expected =
    match SRT.plan reset (SRT.Chamber_1pk anchor2) with
    | Ok p -> p
    | Error e -> fail e
  in
  let logs = ref [] in
  let timed_logs = ref [] in
  let result =
    with_clock ~t0:anchor.anchor_time_ms (fun () ->
        TW.run
          ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. }
          ~log:(fun l ->
            logs := l :: !logs;
            timed_logs := (Effects.now (), l) :: !timed_logs)
          ~wall_now_ms:(fun () -> wall_ms)
          ~on_phase:(fun ~phase:_ ?target:_ ?countdowns:_ () -> ())
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:(locks anchor2) continuous anchor)
  in
  let outcome = match result with Ok o -> o | Error e -> fail e in
  check "fallback triggers on the reset model" (outcome.plan.model = Reset);
  check "fallback triggers the reset plan's target"
    (outcome.plan.hit.advances = expected.hit.advances
    && outcome.plan.confirm_t_ms = expected.confirm_t_ms);
  let triggering =
    Printf.sprintf "Triggering adv=%d on the reset model." expected.hit.advances
  in
  check "logs which model triggered" (List.mem triggering !logs);
  (* With no blinks to refine on, the refinement watches until 3 s before the
     fallback's open, then the press falls back on the reset plan. *)
  let refinement_end =
    List.find_map
      (fun (t, l) ->
        if String.starts_with ~prefix:"Late refinement: 0 re-identifications" l
        then Some t
        else None)
      !timed_logs
  in
  check "refinement watched until 3 s before the fallback's open"
    (match refinement_end with
    | Some t ->
        t >= expected.open_t_ms -. 3_000. && t < expected.open_t_ms -. 1_000.
    | None -> false);
  check "logs the final press and its anchor"
    (List.exists
       (String.starts_with
          ~prefix:
            (Printf.sprintf
               "Final press on the reset model from the final anchor adv=%d..%d"
               anchor2.advances_to_first_blink anchor2.advances_to_last_blink))
       !logs)

(* max_advance caps the in-chamber search: a cap just short of the first
   plan's target leaves nothing to plan, and a cap at it keeps the plan. *)
let () =
  let wrapped = SRT.Chamber_1pk anchor in
  let capped cap =
    { tcfg with search = { tcfg.search with max_target_advance = Some cap } }
  in
  let p0 = match SRT.plan tcfg wrapped with Ok p -> p | Error e -> fail e in
  check "cap below the first target plans nothing"
    (Result.is_error (SRT.plan (capped (p0.hit.advances - 1)) wrapped));
  match SRT.plan (capped p0.hit.advances) wrapped with
  | Ok p -> check "cap at the target keeps it" (p.hit.advances = p0.hit.advances)
  | Error e -> fail e

(* The final re-anchor lands past the first plan's target, so the re-plan must
   pick a later advance. Uncapped it does; capped at the first target, it plans
   nothing, the attempt misses and no press is sent. *)
let () =
  let p0 =
    match SRT.plan tcfg (SRT.Chamber_1pk anchor) with
    | Ok p -> p
    | Error e -> fail e
  in
  let anchor2 =
    {
      anchor with
      advances_to_last_blink = p0.hit.advances;
      anchor_time_ms =
        anchor.anchor_time_ms
        +. float_of_int (p0.hit.advances - anchor.advances_to_last_blink)
           *. anchor.fitted_tick_seconds *. 1000.;
    }
  in
  let run_with cfg presses =
    with_clock ~presses ~t0:anchor.anchor_time_ms (fun () ->
        TW.run
          ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. }
          ~log:(fun _ -> ())
          ~wall_now_ms:(fun () -> wall_ms)
          ~on_phase:(fun ~phase:_ ?target:_ ?countdowns:_ () -> ())
          ~prepare_for_trigger:(fun () -> ())
          ~reidentify_with_bounds:(locks anchor2) cfg anchor)
  in
  (match run_with tcfg (ref []) with
  | Ok o ->
      check "uncapped re-plan moves past the first target"
        (o.plan.hit.advances > p0.hit.advances)
  | Error e -> fail e);
  let capped =
    {
      tcfg with
      search = { tcfg.search with max_target_advance = Some p0.hit.advances };
    }
  in
  let presses = ref [] in
  check "capped re-plan finds nothing"
    (Result.is_error (run_with capped presses));
  check "no press after a capped re-plan" (!presses = [])
