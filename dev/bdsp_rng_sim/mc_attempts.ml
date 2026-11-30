(* Per console attempt (logged final anchor, logged plan), Monte Carlo over
   the true tick (fitted + tick error delta ~ N(0, sigma)) and the Pokemon
   blink phase (uniform in the anchor's window): the advance the press really
   lands on under the reset model (chamber until the open, then a timeline
   restarted at the open) and under the continuous model (chamber timeline
   through the confirm). Prints, per attempt, the distribution of
   (encounter - target) for A_reset = 84 (offset-0 frame) and A_cont = 85, and
   the likelihood of all outcomes for each constant offset k. *)
module SE = Bdsp_rng.Static_encounter
module ST = Bdsp_rng.Static_targets
module STL = Bdsp_rng.Static_timeline
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module SRT = Bdsp_blink_rng.Static_rng_trigger
module STM = Bdsp_blink_rng.Static_trigger_model

type obs = Hit | Miss | Landed of int * int
type a = { name : string; tid : string; seed : int * int * int * int; adv : int; tick : float;
  pk : float * float; off : int; calib : bool; start : int; target : int; obs : obs }

let fx ?(off = 0) ?(calib = false) name tid seed adv tick pk start target obs =
  { name; tid; seed; adv; tick; pk; off; calib; start; target; obs }

let atts = [
  fx "latias t3" "latias" (0x69beaca8, 0x916975dd, 0x4f849c12, 0x0dd02f8f) 387 1.0205 (0.00, 0.49) 446 537 Hit;
  fx "latios t5 calib" "latios" ~calib:true (0xae811b79, 0xcc9e51c6, 0xff96ce0c, 0xe52f48ae) 515 1.0183 (0.39, 1.02) 525 615 (Landed (616, 618));
  fx "latios t6 calib" "latios" ~calib:true (0xdf851afd, 0xd93b560f, 0x396e6984, 0x4c05b5ae) 492 1.0200 (7.01, 7.22) 502 592 (Landed (593, 595));
  fx "latios t7" "latios" ~off:2 (0x21b405c0, 0xf0a0de39, 0x16419217, 0x931721f6) 2008 1.0166 (7.40, 7.87) 2047 2139 Hit;
  fx "latios t4a2" "latios" (0x18cfa194, 0x06edcee6, 0xa08a37fd, 0x5ce95798) 2687 1.0165 (2.83, 3.35) 2734 2824 Miss;
  fx "latios t4a3" "latios" (0xeb816012, 0x98e0f3fd, 0xe0e6d6b5, 0xf362b9cf) 2530 1.0183 (8.72, 8.83) 2586 2676 Miss;
  fx "latios t9a1" "latios" ~off:2 (0xa6180a23, 0x1ba25735, 0xb0d08116, 0xedbcffb6) 2407 1.0149 (4.06, 9.47) 2492 2584 Miss;
  fx "latios t9a3" "latios" ~off:2 (0xb17e693a, 0x4ff68a0e, 0x1b979e14, 0xefb1b134) 1785 1.0213 (4.88, 5.75) 1842 1934 Miss;
  fx "latios t9a8" "latios" ~off:2 (0x11407c12, 0x4eab2e79, 0x38b54e75, 0xca9cda6d) 1460 1.0188 (0.52, 5.53) 1497 1590 Hit;
  fx "latios t13a1" "latios" (0x1b6073ea, 0x3c2daa19, 0xa32bcf96, 0x35739c86) 3094 1.0169 (4.07, 4.65) 4512 4604 Miss;
  fx "latios t14a1" "latios" (0x4222b716, 0x34bfebcc, 0x413116e9, 0x937bd0ae) 2110 1.0179 (2.92, 3.04) 2191 2281 Miss;
]

let fail m = prerr_endline m; exit 1
let ok = function Ok x -> x | Error e -> fail e

let anchor_of f : ICR.anchor =
  let s0, s1, s2, s3 = f.seed in
  { base_state = { s0; s1; s2; s3 }; anchor_time_ms = 0.; advances_to_first_blink = f.adv;
    advances_to_last_blink = f.adv; next_pokemon_blink_min_seconds = fst f.pk;
    next_pokemon_blink_max_seconds = snd f.pk; fitted_tick_seconds = f.tick; gaps = [] }

let cfg_of f =
  let base = Option.get (ST.find f.tid) in
  let target = { base with advances_after_accept = base.advances_after_accept + f.off;
    advances_after_chamber_confirm = base.advances_after_chamber_confirm + f.off } in
  let accept (p : SE.pokemon) = f.calib || p.shiny <> SE.Not_shiny in
  { (SRT.default_config ~target ~accept) with aim_offset_ms = 200.; trigger_model = STM.Reset }

let rng = Random.State.make [| 42 |]
let gauss () =
  let u = Random.State.float rng 1. and v = Random.State.float rng 1. in
  sqrt (-2. *. log (u +. 1e-300)) *. cos (2. *. Float.pi *. v)

let count_before evs t = List.length (List.filter (fun (e : STL.event) -> e.time_seconds < t) evs)

(* One draw: true tick, phase, latency -> (reset count at confirm, chamber count at confirm). *)
let draw f (p : SRT.plan) ~tick ~phase ~lat =
  let an = { (anchor_of f) with fitted_tick_seconds = tick } in
  let open_s = p.open_t_ms /. 1000. and conf_s = (p.confirm_t_ms /. 1000.) +. lat in
  let evs = ok (STM.chamber_events an ~first_pokemon_blink_seconds:phase ~duration_seconds:(conf_s +. 5.)) in
  let first = STM.first_chamber_advance an in
  let start' = first + count_before evs open_s in
  let cont = first + count_before evs conf_s in
  let ctx : STL.context = { npcs = 1; pokemon_models = 1; white_delay_seconds = 0.; advance_delay = 0;
    advances_after_accept = 84; tick_seconds = tick } in
  let rev = ok (STL.simulate_timeline (STM.state_at an.base_state start') ~context:ctx ~duration_seconds:(conf_s -. open_s +. 3.)) in
  (start', start' + count_before rev (conf_s -. open_s), cont)

let base_a f = (Option.get (ST.find f.tid)).advances_after_accept
let base_c f = (Option.get (ST.find f.tid)).advances_after_chamber_confirm

let consistent f enc = match f.obs with
  | Hit -> enc = f.target | Miss -> enc <> f.target | Landed (lo, hi) -> enc >= lo && enc <= hi

let n = 400
let () =
  let sigmas = [ 0.0; 0.001; 0.002; 0.004 ] in
  let lat = float_of_string (if Array.length Sys.argv > 1 then Sys.argv.(1) else "0") in
  let ks = [ -1; 0; 1; 2; 3 ] in
  (* loglik.(model)(sigma)(k) *)
  let ll = Hashtbl.create 16 in
  List.iter (fun f ->
    let p = ok (SRT.plan (cfg_of f) (anchor_of f)) in
    if p.timeline_start_advance <> f.start || p.hit.advances <> f.target then
      fail (Printf.sprintf "%s: plan start %d target %d" f.name p.timeline_start_advance p.hit.advances);
    Printf.printf "== %s [%s] off=%+d open=%.1fs after anchor, pk width %.2f\n" f.name
      (match f.obs with Hit -> "HIT" | Miss -> "miss" | Landed (a, b) -> Printf.sprintf "landed %d..%d" a b)
      f.off (p.open_t_ms /. 1000.) (snd f.pk -. fst f.pk);
    List.iter (fun sg ->
      let hs = Hashtbl.create 8 and hr = Hashtbl.create 8 and hc = Hashtbl.create 8 in
      let bump h k = Hashtbl.replace h k (1 + Option.value ~default:0 (Hashtbl.find_opt h k)) in
      let draws = List.init n (fun _ ->
        let tick = f.tick +. (sg *. gauss ()) in
        let phase = fst f.pk +. Random.State.float rng (snd f.pk -. fst f.pk +. 1e-9) in
        let s', r, c = draw f p ~tick ~phase ~lat in
        bump hs (s' - f.start); bump hr (r + base_a f - f.target); bump hc (c + base_c f - f.target);
        (r, c)) in
      let show h = Hashtbl.fold (fun k v acc -> (k, v) :: acc) h [] |> List.sort compare
        |> List.map (fun (k, v) -> Printf.sprintf "%+d:%.0f%%" k (100. *. float v /. float n)) |> String.concat " " in
      Printf.printf "  sigma=%.3f  start-dev {%s}  reset enc-target(A=84,k=0) {%s}  cont enc-target(A=85) {%s}\n"
        sg (show hs) (show hr) (show hc);
      List.iter (fun k ->
        let pr = float (List.length (List.filter (fun (r, _) -> consistent f (r + base_a f + k)) draws)) /. float n in
        let pc = float (List.length (List.filter (fun (_, c) -> consistent f (c + base_c f + k)) draws)) /. float n in
        let add key pv = let v = Option.value ~default:0. (Hashtbl.find_opt ll key) in
          Hashtbl.replace ll key (v +. log (Float.max pv 0.005)) in
        add ("reset", sg, k) pr; add ("cont", sg, k) pc) ks) sigmas) atts;
  print_endline "\nlog-likelihood of all 11 outcomes (floor 0.5% per attempt):";
  List.iter (fun m -> List.iter (fun sg ->
    Printf.printf "  %-5s sigma=%.3f  %s\n" m sg
      (String.concat "  " (List.map (fun k -> Printf.sprintf "k=%+d:%6.2f" k (Hashtbl.find ll (m, sg, k))) ks))) sigmas)
    [ "reset"; "cont" ]

(* Delay sweep: with the press moved by [lat] seconds, P(encounter = target)
   per attempt, under the continuous model (A = 85) and under the reset model
   in the run's own frame (A = 84 + offset). sigma 0.002. *)
let () =
  if Array.length Sys.argv > 2 && Sys.argv.(2) = "sweep" then begin
    print_endline "\nDelay sweep, P(hit target) per attempt  [cont A=85 | reset A=84+off]";
    let lats = List.init 25 (fun i -> -0.6 +. (0.05 *. float i)) in
    List.iter (fun lat ->
      let cells = List.map (fun f ->
        let p = ok (SRT.plan (cfg_of f) (anchor_of f)) in
        let m = 200 in
        let hc = ref 0 and hr = ref 0 in
        for _ = 1 to m do
          let tick = f.tick +. (0.002 *. gauss ()) in
          let phase = fst f.pk +. Random.State.float rng (snd f.pk -. fst f.pk +. 1e-9) in
          let _, r, c = draw f p ~tick ~phase ~lat in
          if c + base_c f = f.target then incr hc;
          if r + base_a f + f.off = f.target then incr hr
        done;
        Printf.sprintf "%3.0f|%3.0f" (100. *. float !hc /. float m) (100. *. float !hr /. float m)) atts in
      Printf.printf "%+.2fs %s\n%!" lat (String.concat " " cells)) lats;
    Printf.printf "columns: %s\n" (String.concat ", " (List.map (fun f -> f.name) atts))
  end
