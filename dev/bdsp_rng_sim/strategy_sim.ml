(* Final 1PK re-anchor strategy study.

   Truth: the continuous chamber timeline (1 player ticking with a wandering
   period, 1 Pokemon model blinking from its rolls) on a real console seed,
   events ordered exactly as Static_timeline orders them. The encounter is the
   advance next consumed at the press plus 85 (Latios' chamber delay), which
   is the model the console outcomes support (mc_attempts.ml).

   Observer: player blinks (rolls whose bits say blink) at their true times
   plus Gaussian noise, types from the roll. The real re-identifier core
   (In_chamber_window.evaluate -> Mixed_reidentifier) runs after every new
   blink, as In_chamber_reidentifier does, with its lock rule (unique match
   and Pokemon phase width <= 1.0 s, max 24 blinks, keep the tightest), then
   the real planner (Static_rng_trigger.plan, continuous; reset as the
   fallback the program uses). *)

module XS = Bdsp_rng.Xorshift128
module BM = Bdsp_rng.Blink_model
module BE = Bdsp_rng.Blink_extraction
module SE = Bdsp_rng.Static_encounter
module ST = Bdsp_rng.Static_targets
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module Win = Bdsp_blink_rng.In_chamber_window
module SRT = Bdsp_blink_rng.Static_rng_trigger
module STM = Bdsp_blink_rng.Static_trigger_model

let rng = Random.State.make [| 7 |]

let gauss () =
  let u = Random.State.float rng 1. and v = Random.State.float rng 1. in
  sqrt (-2. *. log (u +. 1e-300)) *. cos (2. *. Float.pi *. v)

(* ---- model parameters (set from the console data, see the report) ---- *)
let sigma_obs = ref 0.025 (* blink timestamp noise, s *)
let wander_sd = ref 0.0025 (* stationary sd of the tick period, s *)
let wander_tau = ref 40.0 (* correlation time of the period, s *)
let press_jitter = 0.005
let tick_mean = 1.0180
let tick_between_boots = 0.0015

(* ---- truth ---- *)
type tev = { t : float; adv : int; player : bool; roll : int }

(* Events from [state] (advance [a0]) at t=0 until [dur]; the player's period
   follows an OU process around [p0]. Same ordering rule as Static_timeline:
   the earliest actor fires; ties go to the player (index 0). *)
let truth ~state ~a0 ~p0 ~first_tick ~first_pk ~dur =
  let r = XS.create state in
  let a = exp (-.p0 /. !wander_tau) in
  let s = !wander_sd *. sqrt (1. -. (a *. a)) in
  let w = ref (!wander_sd *. gauss ()) in
  let tp = ref first_tick and tk = ref first_pk in
  let acc = ref [] and adv = ref a0 in
  while Float.min !tp !tk <= dur do
    let roll = XS.next r in
    if !tp <= !tk then (
      acc := { t = !tp; adv = !adv; player = true; roll } :: !acc;
      w := (a *. !w) +. (s *. gauss ());
      tp := !tp +. p0 +. !w)
    else (
      acc := { t = !tk; adv = !adv; player = false; roll } :: !acc;
      tk := !tk +. BM.pokemon_blink_interval roll);
    incr adv
  done;
  Array.of_list (List.rev !acc)

let next_adv_at evs t =
  (* advance next consumed at time t *)
  let n = Array.length evs in
  let rec go i = if i < n && evs.(i).t < t then go (i + 1) else i in
  let i = go 0 in
  if i < n then evs.(i).adv else evs.(n - 1).adv + 1

let blinks evs ~from ~until =
  Array.to_list evs
  |> List.filter (fun e -> e.player && e.t >= from && e.t <= until && BM.npc_blinks e.roll)
  |> List.map (fun e ->
         { BE.seconds = e.t +. (!sigma_obs *. gauss ()); blink_type = BM.npc_blink_type e.roll })
  |> List.sort (fun (x : BE.blink_event) y -> compare x.seconds y.seconds)

(* ---- re-identifier, as In_chamber_reidentifier runs it, over blink events ---- *)
let latios = Option.get (ST.find "latios")

let cfg model =
  let accept (p : SE.pokemon) = p.shiny <> SE.Not_shiny in
  { (SRT.default_config ~target:latios ~accept) with aim_offset_ms = 200.; trigger_model = model }

let cont_cfg = cfg STM.Continuous
let reset_cfg = cfg STM.Reset

let anchor_of ~base ~origin ~last_ev_s (r : Bdsp_rng.Mixed_reidentifier.result) : ICR.anchor =
  {
    base_state = base;
    anchor_time_ms = (origin +. last_ev_s) *. 1000.;
    advances_to_first_blink = r.advances_to_first_blink;
    advances_to_last_blink = r.advances_to_last_blink;
    next_pokemon_blink_min_seconds = r.next_pokemon_blink_min_seconds;
    next_pokemon_blink_max_seconds = r.next_pokemon_blink_max_seconds;
    fitted_tick_seconds = r.fitted_tick_seconds;
    gaps = [];
  }

let width (a : ICR.anchor) = a.next_pokemon_blink_max_seconds -. a.next_pokemon_blink_min_seconds

(* A continuous plan for exactly [target] from [anchor], if any. *)
let robust = ref false

(* Every phase in the window (0.02 s grid), not only its two ends, puts the
   confirm in the planned gap with [robust_guard] clearance. *)
let robust_guard = 0.15

let phase_robust (anchor : ICR.anchor) (p : SRT.plan) =
  let at = anchor.anchor_time_ms /. 1000. in
  let conf = (p.confirm_t_ms /. 1000.) -. at in
  let want = p.hit.advances - latios.advances_after_chamber_confirm in
  let first = STM.first_chamber_advance anchor in
  let lo = anchor.next_pokemon_blink_min_seconds and hi = anchor.next_pokemon_blink_max_seconds in
  let steps = max 1 (int_of_float ((hi -. lo) /. 0.02)) in
  let ok = ref true in
  for i = 0 to steps do
    if !ok then
      let ph = lo +. ((hi -. lo) *. float i /. float steps) in
      match STM.chamber_events anchor ~first_pokemon_blink_seconds:ph ~duration_seconds:(conf +. 3.) with
      | Error _ -> ok := false
      | Ok evs ->
          let before = List.length (List.filter (fun (e : Bdsp_rng.Static_timeline.event) -> e.time_seconds < conf) evs) in
          let clear = List.for_all (fun (e : Bdsp_rng.Static_timeline.event) -> Float.abs (e.time_seconds -. conf) >= robust_guard) evs in
          if first + before <> want || not clear then ok := false
  done;
  !ok

let cont_plan_for anchor target =
  match SRT.plan cont_cfg anchor with
  | Ok p when p.hit.advances = target && ((not !robust) || phase_robust anchor p) -> Some p
  | _ -> None

let evaluate ~base ~smin ~smax evs =
  Win.evaluate ~base_state:base ~search_min:smin ~search_max:smax ~min_blinks:8 ~tick_seconds:None
    ~order_swap_tolerance:Bdsp_rng.Mixed_reidentifier.default_order_swap_tolerance ~gaps:[] evs

type strategy = {
  sname : string;
  lead : float; (* re-anchor starts this long before the first plan's open *)
  margin : float option; (* deadline: this long before the open; None = 300 s timeout *)
  lock_width : float;
  need_plan : bool; (* lock only when a continuous plan for the target exists *)
  refine : bool; (* keep watching after the lock and re-plan on the latest blinks *)
  refine_window : int; (* blinks used by a refinement *)
  fallback : bool; (* reset-model press when no continuous plan *)
  robust_check : bool; (* require every phase in the window to agree *)
}

type outcome = Hit | Off of int | Lost_overrun | Lost_no_anchor | Retarget | No_cont_plan

(* Re-anchor watch: returns the kept anchor and the time it was decided. *)
let reanchor st ~base ~origin ~stop ~smin ~smax ~target ~(obs : BE.blink_event list) =
  let best = ref None in
  let rec loop seen count = function
    | [] -> (!best, stop)
    | (e : BE.blink_event) :: rest ->
        if e.seconds > stop then (!best, stop)
        else
          let seen = seen @ [ { e with seconds = e.seconds -. origin } ] in
          let count = count + 1 in
          if count < 8 then loop seen count rest
          else
            let now = e.seconds +. 0.5 in
            match evaluate ~base ~smin ~smax seen with
            | Win.Matched { result; last_ev_s } ->
                let a = anchor_of ~base ~origin ~last_ev_s result in
                (match !best with
                 | Some b when width b < width a -> ()
                 | _ -> best := Some a);
                let ok_width = width a <= st.lock_width in
                let ok_plan = (not st.need_plan) || cont_plan_for a target <> None in
                if ok_width && ok_plan then (Some a, now)
                else if count >= 24 && not st.need_plan then (!best, now)
                else loop seen count rest
            | Win.Ambiguous _ ->
                if count >= 24 && not st.need_plan then (!best, now) else loop seen count rest
            | Win.No_match _ -> (
                match !best with Some _ -> (!best, now) | None -> loop seen count rest)
  in
  loop [] 0 obs

(* Late refinement: re-identify on the last [k] blinks before [until] in a
   narrow window after [anchor]; the latest one with a continuous plan for the
   target wins. *)
let refine st ~base ~anchor ~target ~(obs : BE.blink_event list) ~after ~until =
  let lo = anchor.ICR.advances_to_first_blink in
  let cur = ref anchor in
  let window = ref [] in
  List.iter
    (fun (e : BE.blink_event) ->
      if e.seconds <= until then (
        window := !window @ [ e ];
        if List.length !window > st.refine_window then window := List.tl !window;
        if e.seconds > after && List.length !window >= 8 then
          let origin = (List.hd !window).seconds in
          let rel = List.map (fun (x : BE.blink_event) -> { x with seconds = x.seconds -. origin }) !window in
          match evaluate ~base ~smin:lo ~smax:target rel with
          | Win.Matched { result; last_ev_s } ->
              let a = anchor_of ~base ~origin ~last_ev_s result in
              (* the planned open must still be ahead of this blink *)
              (match cont_plan_for a target with
               | Some p when p.open_t_ms /. 1000. > e.seconds +. 3.0 -> cur := a
               | _ -> ())
          | _ -> ()))
    obs;
  !cur

let seeds =
  [ (0x69beaca8, 0x916975dd, 0x4f849c12, 0x0dd02f8f); (0xae811b79, 0xcc9e51c6, 0xff96ce0c, 0xe52f48ae);
    (0xdf851afd, 0xd93b560f, 0x396e6984, 0x4c05b5ae); (0x21b405c0, 0xf0a0de39, 0x16419217, 0x931721f6);
    (0x18cfa194, 0x06edcee6, 0xa08a37fd, 0x5ce95798); (0xeb816012, 0x98e0f3fd, 0xe0e6d6b5, 0xf362b9cf);
    (0xa6180a23, 0x1ba25735, 0xb0d08116, 0xedbcffb6); (0xb17e693a, 0x4ff68a0e, 0x1b979e14, 0xefb1b134);
    (0x11407c12, 0x4eab2e79, 0x38b54e75, 0xca9cda6d); (0x1b6073ea, 0x3c2daa19, 0xa32bcf96, 0x35739c86);
    (0x4222b716, 0x34bfebcc, 0x413116e9, 0x937bd0ae); (0x341b3286, 0xc448874c, 0xb8754877, 0xd060cac8);
    (0xdb8462c5, 0x1e28ad5d, 0x6d9df91d, 0xc1366d19) ]
  |> List.map (fun (s0, s1, s2, s3) -> ({ s0; s1; s2; s3 } : XS.state))

(* Shiny targets of each seed in [1000, 3500], cached. *)
let targets =
  List.map
    (fun s ->
      let sr = SE.searcher s latios.template ~tsv:0 ~synchronize_nature:None in
      (s, List.map (fun (h : SE.hit) -> h.advances)
             (SE.scan sr ~min_advances:1000 ~max_advances:3500 ~accept:(fun p -> p.shiny <> SE.Not_shiny))))
    seeds
  |> List.filter (fun (_, l) -> l <> [])

type scenario = { base : XS.state; target : int; evs : tev array; open_s : float; a0 : int }

(* One world: the truth from 420 advances before the target, and the first
   plan's open (its error = the first anchor's drift). *)
let scenario () =
  let base, ts = List.nth targets (Random.State.int rng (List.length targets)) in
  let target = List.nth ts (Random.State.int rng (List.length ts)) in
  let a0 = target - 470 in
  let state = STM.state_at base a0 in
  let p0 = tick_mean +. (tick_between_boots *. gauss ()) in
  let evs =
    truth ~state ~a0 ~p0 ~first_tick:(Random.State.float rng p0)
      ~first_pk:(Random.State.float rng 12.285) ~dur:600.
  in
  (* true time of the gap where the next advance is target-85 *)
  let ci = target - latios.advances_after_chamber_confirm - a0 in
  let t_conf = (evs.(ci - 1).t +. evs.(ci).t) /. 2. in
  let open_s = t_conf -. 5.5 +. (3.0 *. gauss ()) in
  { base; target; evs; open_s; a0 }

let judge sc press_s =
  let adv = next_adv_at sc.evs (press_s +. (press_jitter *. gauss ())) in
  let enc = adv + latios.advances_after_chamber_confirm in
  if enc = sc.target then Hit else Off (enc - sc.target)

type result = { out : outcome; dur : float; horizon : float; fellback : bool; width_ : float }

let run_strategy st sc =
  robust := st.robust_check;
  let start = sc.open_s -. st.lead in
  let stop = match st.margin with Some m -> sc.open_s -. m | None -> start +. 300. in
  let obs = blinks sc.evs ~from:start ~until:(sc.open_s +. 10.) in
  let est = next_adv_at sc.evs start + Random.State.int rng 21 - 10 in
  let smin = max 50 (est - 240) in
  let anchor, decided =
    reanchor st ~base:sc.base ~origin:start ~stop ~smin ~smax:sc.target ~target:sc.target ~obs
  in
  match anchor with
  | None -> { out = Lost_no_anchor; dur = decided -. start; horizon = nan; fellback = false; width_ = nan }
  | Some a ->
      let a =
        if st.refine then
          refine st ~base:sc.base ~anchor:a ~target:sc.target ~obs ~after:(a.anchor_time_ms /. 1000.)
            ~until:(sc.open_s +. 4.)
        else a
      in
      let mk out press fb =
        { out; dur = decided -. start; horizon = press -. (a.anchor_time_ms /. 1000.); fellback = fb; width_ = width a }
      in
      (match cont_plan_for a sc.target with
       | Some p -> mk (judge sc (p.confirm_t_ms /. 1000.)) (p.confirm_t_ms /. 1000.) false
       | None -> (
           (* overrun: the anchor is past the target's reach *)
           let reach = a.advances_to_last_blink + 20 > sc.target - 90 in
           if reach then mk Lost_overrun nan false
           else
             match SRT.plan cont_cfg a with
             | Ok p when p.hit.advances > sc.target && not st.fallback -> mk Retarget nan false
             | _ when not st.fallback -> mk No_cont_plan nan false
             | _ -> (
                 match SRT.plan reset_cfg a with
                 | Ok p when p.hit.advances = sc.target ->
                     mk (judge sc (p.confirm_t_ms /. 1000.)) (p.confirm_t_ms /. 1000.) true
                 | Ok _ -> mk Retarget nan true
                 | Error _ -> mk Lost_overrun nan true)))

let strategies =
  let b = { sname = ""; lead = 240.; margin = Some 30.; lock_width = 1.0; need_plan = false;
            refine = false; refine_window = 16; fallback = true; robust_check = false } in
  [
    { b with sname = "a old: 120s lead, no cap"; lead = 120.; margin = None };
    { b with sname = "b #490: 240s lead, 30s cap" };
    { b with sname = "c 240s + stop when w<=0.5 & cont plan"; lock_width = 0.5; need_plan = true };
    { b with sname = "d c + late refinement (16 blinks)"; lock_width = 0.5; need_plan = true; refine = true };
    { b with sname = "d' c + late refinement (10 blinks)"; lock_width = 0.5; need_plan = true; refine = true; refine_window = 10 };
    { b with sname = "e1 b + late refinement"; refine = true };
    { b with sname = "e2 300s lead + c + refine"; lead = 300.; lock_width = 0.5; need_plan = true; refine = true };
    { b with sname = "e3 b, no reset fallback"; fallback = false };
    { b with sname = "f c + whole-window phase check"; lock_width = 0.5; need_plan = true; robust_check = true };
    { b with sname = "g d + whole-window phase check"; lock_width = 0.5; need_plan = true; refine = true; robust_check = true };
    { b with sname = "h g, no reset fallback"; lock_width = 0.5; need_plan = true; refine = true; robust_check = true; fallback = false };
    { b with sname = "j g, refinement on the last 40 blinks"; lock_width = 0.5; need_plan = true; refine = true; robust_check = true; refine_window = 40 };
    { b with sname = "k j with 300s lead"; lead = 300.; lock_width = 0.5; need_plan = true; refine = true; robust_check = true; refine_window = 40 };
    { b with sname = "i g with 180s lead"; lead = 180.; lock_width = 0.5; need_plan = true; refine = true; robust_check = true };
  ]

(* Calibration of the wander: fit the first 40 s of blinks (the code's gap
   fit), extrapolate, rms error by horizon, as extrap.ml measures it. *)
let calibrate () =
  let bins = Array.make 5 (0., 0) in
  for _ = 1 to 600 do
    let p0 = tick_mean in
    let base = List.hd seeds in
    let evs = truth ~state:(STM.state_at base (Random.State.int rng 5000)) ~a0:0 ~p0 ~first_tick:0.5
        ~first_pk:3. ~dur:170. in
    let obs = blinks evs ~from:0. ~until:170. in
    match obs with
    | [] -> ()
    | first :: _ ->
        let fitset = List.filter (fun (e : BE.blink_event) -> e.seconds -. first.seconds <= 40.) obs in
        if List.length fitset >= 5 then
          let p = (Option.get (BE.fit_tick_period fitset)).period_seconds in
          let last = (List.nth fitset (List.length fitset - 1)).seconds in
          (* true tick index difference from the truth *)
          let truth_tick tt =
            let c = ref 0 in
            Array.iter (fun e -> if e.player && e.t <= tt +. 0.2 then incr c) evs; !c in
          let kl = truth_tick last in
          List.iter (fun (e : BE.blink_event) ->
            let h = e.seconds -. last in
            if h > 0. then
              let k = float (truth_tick e.seconds - kl) in
              let err = h -. (k *. p) in
              let i = min 4 (int_of_float (h /. 25.)) in
              let s, n = bins.(i) in bins.(i) <- (s +. (err *. err), n + 1))
            obs
  done;
  Array.iteri (fun i (s, n) -> Printf.printf "  horizon %3d-%3ds n=%4d rms=%.3f\n" (i * 25) ((i + 1) * 25) n (sqrt (s /. float n))) bins

let () =
  let mode = Sys.argv.(1) in
  if Array.length Sys.argv > 3 then (wander_sd := float_of_string Sys.argv.(3); wander_tau := float_of_string Sys.argv.(4));
  if Array.length Sys.argv > 5 then sigma_obs := float_of_string Sys.argv.(5);
  Printf.printf "params: sigma_obs=%.3f wander_sd=%.4f tau=%.0f\n%!" !sigma_obs !wander_sd !wander_tau;
  if mode = "calib" then calibrate ()
  else
    let n = int_of_string Sys.argv.(2) in
    let scs = List.init n (fun _ -> scenario ()) in
    List.iter
      (fun st ->
        let rs = List.map (run_strategy st) scs in
        let cnt f = List.length (List.filter f rs) in
        let pct k = 100. *. float k /. float n in
        let ci k = let p = float k /. float n in 196. *. sqrt (p *. (1. -. p) /. float n) in
        let hit = cnt (fun r -> r.out = Hit) in
        let off = cnt (fun r -> match r.out with Off _ -> true | _ -> false) in
        let over = cnt (fun r -> r.out = Lost_overrun) in
        let noa = cnt (fun r -> r.out = Lost_no_anchor) in
        let other = cnt (fun r -> r.out = Retarget || r.out = No_cont_plan) in
        let fb = cnt (fun r -> r.fellback) in
        let fbhit = cnt (fun r -> r.fellback && r.out = Hit) in
        let durs = List.sort compare (List.map (fun r -> r.dur) rs) in
        let q x = List.nth durs (int_of_float (x *. float (n - 1))) in
        let hz = List.filter (fun h -> not (Float.is_nan h)) (List.map (fun r -> r.horizon) rs) |> List.sort compare in
        let hq x = if hz = [] then nan else List.nth hz (int_of_float (x *. float (List.length hz - 1))) in
        Printf.printf
          "%-40s hit %5.1f%%+-%.1f  off>=1 %5.1f%%  overrun %4.1f%%  no-anchor %4.1f%%  retarget/no-plan %4.1f%%  fallback %4.1f%% (hit %d)  dur p50 %.0fs p90 %.0fs  anchor->press p50 %.0fs p90 %.0fs\n%!"
          st.sname (pct hit) (ci hit) (pct off) (pct over) (pct noa) (pct other) (pct fb) fbhit (q 0.5) (q 0.9)
          (hq 0.5) (hq 0.9))
      (if mode = "all" then strategies else List.filter (fun s -> String.sub s.sname 0 1 = mode) strategies)
