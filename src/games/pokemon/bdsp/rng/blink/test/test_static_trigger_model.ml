(* Console attempts rebuilt from their logged anchors: the 8 Latios/Latias
   attempts of 2026-11-29 (runs static-rng-testing-3..9) and the 2 Groudon
   attempts of 2026-11-27 logged with a Pokemon blink phase (runs 21, 22).
   Each fixture's reset plan must reproduce the logged start, confirm and
   target; the continuous model must explain each outcome. *)

module SE = Bdsp_rng.Static_encounter
module ST = Bdsp_rng.Static_targets
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module SRT = Bdsp_blink_rng.Static_rng_trigger
module STM = Bdsp_blink_rng.Static_trigger_model

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label cond = if not cond then fail label

(* What the console showed: a shiny on target, a non-shiny (not on target),
   or a calibration catch whose stats fit this advance range. *)
type observed = Hit | Miss | Landed_in of int * int

type fixture = {
  name : string;
  target_id : string;
  seed : int * int * int * int;
  anchor_advance : int;
  tick : float;
  pk_min : float;
  pk_max : float;
  advance_offset : int;
  calibration : bool;
  logged_start : int;
  logged_confirm_s : float;
  logged_target : int;
  observed : observed;
}

let fx ?(advance_offset = 0) ?(calibration = false) name target_id seed
    anchor_advance tick (pk_min, pk_max) (logged_start, logged_confirm_s)
    logged_target observed =
  {
    name;
    target_id;
    seed;
    anchor_advance;
    tick;
    pk_min;
    pk_max;
    advance_offset;
    calibration;
    logged_start;
    logged_confirm_s;
    logged_target;
    observed;
  }

let fixtures =
  [
    fx "latias t3" "latias"
      (0x69beaca8, 0x916975dd, 0x4f849c12, 0x0dd02f8f)
      387 1.0205 (0.00, 0.49) (446, 5.613) 537 Hit;
    fx "latios t5 calibration" "latios" ~calibration:true
      (0xae811b79, 0xcc9e51c6, 0xff96ce0c, 0xe52f48ae)
      515 1.0183 (0.39, 1.02) (525, 5.601) 615
      (Landed_in (616, 618));
    fx "latios t6 calibration" "latios" ~calibration:true
      (0xdf851afd, 0xd93b560f, 0x396e6984, 0x4c05b5ae)
      492 1.0200 (7.01, 7.22) (502, 5.536) 592
      (Landed_in (593, 595));
    fx "latios t7" "latios" ~advance_offset:2
      (0x21b405c0, 0xf0a0de39, 0x16419217, 0x931721f6)
      2008 1.0166 (7.40, 7.87) (2047, 5.591) 2139 Hit;
    fx "latios t4 attempt 2" "latios"
      (0x18cfa194, 0x06edcee6, 0xa08a37fd, 0x5ce95798)
      2687 1.0165 (2.83, 3.35) (2734, 5.591) 2824 Miss;
    fx "latios t4 attempt 3" "latios"
      (0xeb816012, 0x98e0f3fd, 0xe0e6d6b5, 0xf362b9cf)
      2530 1.0183 (8.72, 8.83) (2586, 5.601) 2676 Miss;
    fx "latios t9 attempt 1" "latios" ~advance_offset:2
      (0xa6180a23, 0x1ba25735, 0xb0d08116, 0xedbcffb6)
      2407 1.0149 (4.06, 9.47) (2492, 5.582) 2584 Miss;
    fx "latios t9 attempt 3" "latios" ~advance_offset:2
      (0xb17e693a, 0x4ff68a0e, 0x1b979e14, 0xefb1b134)
      1785 1.0213 (4.88, 5.75) (1842, 5.617) 1934 Miss;
    fx "groudon 11-27 t22" "groudon"
      (0x748895a7, 0x80bee3b3, 0x02292227, 0x7a8e22aa)
      2388 1.0194 (4.50, 4.95) (2429, 5.607) 2522 Hit;
    fx "groudon 11-27 t21 attempt 4" "groudon"
      (0x93e704f8, 0xb3b353c0, 0x980a967e, 0xb3b150da)
      3077 1.0160 (1.84, 6.58) (3122, 5.588) 3215 Miss;
  ]

let anchor_of (f : fixture) : ICR.anchor =
  let s0, s1, s2, s3 = f.seed in
  {
    base_state = { s0; s1; s2; s3 };
    anchor_time_ms = 0.0;
    advances_to_first_blink = f.anchor_advance;
    advances_to_last_blink = f.anchor_advance;
    next_pokemon_blink_min_seconds = f.pk_min;
    next_pokemon_blink_max_seconds = f.pk_max;
    fitted_tick_seconds = f.tick;
    gaps = [];
  }

let target_of (f : fixture) =
  match ST.find f.target_id with
  | Some t -> t
  | None -> fail ("unknown target " ^ f.target_id)

(* The config the console run used: the default trigger with delay_ms=200 and
   the run's advance_offset added on top of both models' delays, as the program
   adds it (a manual override). *)
let config_of ?(model = STM.Reset) (f : fixture) =
  let base = target_of f in
  let target =
    {
      base with
      advances_after_accept = base.advances_after_accept + f.advance_offset;
      advances_after_chamber_confirm =
        base.advances_after_chamber_confirm + f.advance_offset;
    }
  in
  let accept (p : SE.pokemon) = f.calibration || p.shiny <> SE.Not_shiny in
  {
    (SRT.default_config ~target ~accept) with
    aim_offset_ms = 200.0;
    trigger_model = model;
  }

let plan_or_fail label cfg anchor =
  match SRT.plan cfg (SRT.Chamber_1pk anchor) with
  | Ok p -> p
  | Error e -> fail (label ^ ": " ^ e)

let counts_or_fail label (p : SRT.plan) =
  match p.confirm_counts with
  | Some c -> c
  | None -> fail (label ^ ": no confirm counts")

let consistent (f : fixture) encounter =
  match f.observed with
  | Hit -> encounter = f.logged_target
  | Miss -> encounter <> f.logged_target
  | Landed_in (lo, hi) -> encounter >= lo && encounter <= hi

let test_reset_plans_reproduce_logs () =
  List.iter
    (fun f ->
      let p = plan_or_fail f.name (config_of f) (anchor_of f) in
      check (f.name ^ ": logged target") (p.hit.advances = f.logged_target);
      check
        (f.name ^ ": logged start")
        (p.timeline_start_advance = f.logged_start);
      check
        (f.name ^ ": logged confirm")
        (Float.abs (p.schedule.confirm_seconds -. f.logged_confirm_s) < 0.0006);
      let c = counts_or_fail f.name p in
      (* The reset plan aims every attempt on target, so its own count always
         predicts a landing: the misses contradict it. *)
      check
        (f.name ^ ": reset count predicts the target")
        (c.reset + (config_of f).target.advances_after_accept = f.logged_target))
    fixtures

(* The runs' advance_offset was calibrated on the reset model; the continuous
   delays (85/87) are fitted with offset 0, so the outcomes are explained with
   the target's own delay. A continuous run passes advance_offset=0: a
   reset-calibrated offset does not carry over. *)
let chamber_encounters (f : fixture) =
  let c =
    counts_or_fail f.name (plan_or_fail f.name (config_of f) (anchor_of f))
  in
  let d = (target_of f).advances_after_chamber_confirm in
  (c.chamber_low + d, c.chamber_high + d)

let test_continuous_explains_outcomes () =
  let ambiguous = ref 0 in
  List.iter
    (fun f ->
      let low, high = chamber_encounters f in
      if low = high then
        check
          (f.name ^ ": continuous prediction fits the outcome")
          (consistent f low)
      else (
        incr ambiguous;
        check
          (f.name ^ ": one blink-phase end fits the outcome")
          (consistent f low || consistent f high)))
    fixtures;
  check "at most half the fixtures are ambiguous"
    (!ambiguous <= List.length fixtures / 2)

(* The four attempts the reset model aimed on target that missed while both
   blink-phase ends agreed: the continuous model names each miss. *)
let test_unambiguous_misses () =
  let misses =
    List.filter
      (fun f ->
        let low, high = chamber_encounters f in
        f.observed = Miss && low = high && low <> f.logged_target)
      fixtures
  in
  check "four unambiguous misses explained" (List.length misses = 4)

let test_continuous_plans () =
  let planned = ref 0 in
  List.iter
    (fun f ->
      let cfg = config_of ~model:STM.Continuous f in
      let anchor = SRT.Chamber_1pk (anchor_of f) in
      match (SRT.plan cfg anchor, SRT.plan cfg anchor) with
      | Error e1, Error e2 -> check (f.name ^ ": same error") (e1 = e2)
      | Ok p, Ok p2 ->
          incr planned;
          check (f.name ^ ": deterministic") (p = p2);
          check (f.name ^ ": aimed continuous") (p.model = STM.Continuous);
          let c = counts_or_fail f.name p in
          let want =
            p.hit.advances - cfg.target.advances_after_chamber_confirm
          in
          check
            (f.name ^ ": both ends agree on the confirm advance")
            (c.chamber_low = want && c.chamber_high = want);
          check
            (f.name ^ ": guard margin")
            (p.schedule.gap_margin_seconds >= cfg.timings.guard_seconds);
          check
            (f.name ^ ": open leads the confirm")
            (p.confirm_t_ms -. p.open_t_ms
            >= (cfg.timings.ready_seconds +. cfg.timings.guard_seconds)
               *. 1000.0)
      | _ -> fail (f.name ^ ": plan not deterministic"))
    fixtures;
  check "some fixture anchors plan a continuous confirm" (!planned > 0)

let test_model_names () =
  check "reset parses" (STM.of_string "reset" = Ok STM.Reset);
  check "continuous parses" (STM.of_string " Continuous " = Ok STM.Continuous);
  check "unknown model rejected" (Result.is_error (STM.of_string "fresh"));
  check "round trip"
    (List.for_all
       (fun m -> STM.of_string (STM.to_string m) = Ok m)
       [ STM.Reset; STM.Continuous ])

let () =
  test_reset_plans_reproduce_logs ();
  test_continuous_explains_outcomes ();
  test_unambiguous_misses ();
  test_continuous_plans ();
  test_model_names ();
  print_endline "OK"
