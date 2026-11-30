(* Expected time per shiny against the advance cap: the whole attempt loop,
   on random seeds whose Latios shiny advances come from the repo's RNG code
   (shiny=any).

   One attempt: seed recovery; pre-check (a shiny in [400, cap], else soft
   reset); slate and first anchor; the in-chamber plan (earliest shiny from
   anchor + 20 up to the cap, else soft reset); the wait to it at the measured
   seconds per advance; the trigger (hit with probability p); battle intro and
   soft reset on a miss. Phase times are medians of the 2026-11-29 runs; argv
   overrides p. *)
module SE = Bdsp_rng.Static_encounter
module ST = Bdsp_rng.Static_targets
module XS = Bdsp_rng.Xorshift128

let seed_s = 369. (* freeze -> seed confirmed, median of 16 *)
let precheck_s = 378. (* freeze -> pre-check miss, median of 10 *)
let reset_s = 50. (* soft reset -> next freeze, median of 20 *)
let slate_s = 30. (* seed confirmed -> chamber re-identification *)
let anchor_s = 86. (* first anchor, median of 14 *)
let s_per_adv = 0.865 (* wait per advance, testing-9 and -13 *)
let battle_s = 15. (* trigger -> verdict *)
let low = 400

let rng = Random.State.make [| 11 |]
let rand32 () = Random.State.bits rng lor ((Random.State.bits rng land 3) lsl 30)
let latios = Option.get (ST.find "latios")

(* Each seed: its shiny advances in [400, 3520] and its anchor advance. *)
let draw () =
  let s : XS.state = { s0 = rand32 (); s1 = rand32 (); s2 = rand32 (); s3 = rand32 () } in
  let sr = SE.searcher s latios.template ~tsv:0 ~synchronize_nature:None in
  let hits = SE.scan sr ~min_advances:low ~max_advances:3520 ~accept:(fun p -> p.shiny <> SE.Not_shiny) in
  (List.map (fun (h : SE.hit) -> h.advances) hits, 390 + Random.State.int rng 131)

let () =
  let ps = List.map float_of_string (List.tl (Array.to_list Sys.argv)) in
  let n = 20000 in
  let worlds = List.init n (fun _ -> draw ()) in
  Printf.printf "%d random seeds; per-attempt phase times: seed %.0fs, pre-check %.0fs, reset %.0fs, slate+anchor %.0fs, %.3fs/adv\n"
    n seed_s precheck_s reset_s (slate_s +. anchor_s) s_per_adv;
  Printf.printf "%-6s %-6s %12s %12s %14s %14s %12s\n" "p" "cap" "min/shiny" "attempts" "pre-check %" "chamber-no %" "triggers";
  List.iter (fun p ->
    List.iter (fun cap ->
      (* expected time and success chance of one attempt *)
      let time = ref 0. and succ = ref 0. and pre = ref 0 and nochamber = ref 0 and trig = ref 0 in
      List.iter (fun (hits, anchor) ->
        if not (List.exists (fun a -> a <= cap) hits) then (
          incr pre; time := !time +. precheck_s +. reset_s)
        else
          match List.find_opt (fun a -> a >= anchor + 20 && a <= cap) hits with
          | None -> incr nochamber; time := !time +. seed_s +. slate_s +. anchor_s +. reset_s
          | Some t ->
              incr trig;
              let base = seed_s +. slate_s +. anchor_s +. (float (t - anchor) *. s_per_adv) +. battle_s in
              time := !time +. base +. ((1. -. p) *. reset_s);
              succ := !succ +. p)
        worlds;
      let per_attempt = !time /. float n and p_succ = !succ /. float n in
      Printf.printf "%-6.2f %-6d %12.0f %12.1f %14.1f %14.1f %12.2f\n" p cap (per_attempt /. p_succ /. 60.)
        (1. /. p_succ) (100. *. float !pre /. float n) (100. *. float !nochamber /. float n)
        (float !trig /. float n /. p_succ))
      [ 1000; 1500; 2000; 2500; 3000; 3500 ])
    (if ps = [] then [ 0.2; 0.5; 0.66; 0.8 ] else ps)
