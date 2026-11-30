(* Offset study: for every console attempt that reached a press, replay its
   final 1PK re-anchor, recount the advance at the confirm under both models,
   list the shiny advances near the target. *)
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module STM = Bdsp_blink_rng.Static_trigger_model
module STL = Bdsp_rng.Static_timeline
module SE = Bdsp_rng.Static_encounter
module XS = Bdsp_rng.Xorshift128

let dir = Sys.argv.(1)

let target : Bdsp_readers.Eye_blink_reader.target =
  { id = "bdsp_eye_chamber";
    box = { x = 0.493; y = 0.539; w = 0.030000000000000027; h = 0.04400000000000004 };
    template = "d952b194401edc44ebc7c339fd716135ca489c34fe797128b059c1d60ebc7f4b" }

let read_lines file =
  In_channel.with_open_text file In_channel.input_all
  |> String.split_on_char '\n' |> List.filter (fun l -> l <> "")

(* Subscribe probe from the slice (template differs per run). *)
let target_of_lines lines =
  let l = List.find (fun l -> String.length l > 0 &&
    (try ignore (Str.search_forward (Str.regexp_string "\"subscribe\"") l 0); true with Not_found -> false)) lines in
  let grab key =
    let re = Str.regexp (Printf.sprintf "\"%s\":\\([-0-9.e]+\\)" key) in
    ignore (Str.search_forward re l 0); float_of_string (Str.matched_group 1 l) in
  let re = Str.regexp "\"template\":\"\\([0-9a-f]+\\)\"" in
  let tpl = try ignore (Str.search_forward re l 0); Str.matched_group 1 l with Not_found -> target.template in
  { target with box = { x = grab "x"; y = grab "y"; w = grab "w"; h = grab "h" }; template = tpl }

let reid ~file ~seed ~search_min ~search_max =
  let lines = read_lines file in
  let tgt = target_of_lines lines in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let base = ICR.default_config ~picture ~target:tgt ~base_state:seed in
  let cfg = { base with bounds = { base.bounds with search_min; search_max }; threshold = 0.20 } in
  match Replay.log_of_lines lines with
  | Error e -> Error e
  | Ok log -> (try Replay.run log (fun () -> ICR.run cfg) with Replay.Divergence e -> Error ("diverged " ^ e))

type att = { name : string; seed : XS.state; tgt : int; off : int; bounds : int * int;
  open_ms : float; confirm_ms : float; start : int; logged_final : int; outcome : string }

let s a b c d : XS.state = { s0 = a; s1 = b; s2 = c; s3 = d }
let atts = [
  { name = "t9a1"; seed = s 0xa6180a23 0x1ba25735 0xb0d08116 0xedbcffb6; tgt = 2584; off = 2; bounds = (2164, 2584);
    open_ms = 2344592.533; confirm_ms = 2350374.483; start = 2492; logged_final = 2407; outcome = "not shiny" };
  { name = "t9a3"; seed = s 0xb17e693a 0x4ff68a0e 0x1b979e14 0xefb1b134; tgt = 1934; off = 2; bounds = (1514, 1934);
    open_ms = 4435855.566; confirm_ms = 4441672.716; start = 1842; logged_final = 1785; outcome = "not shiny" };
  { name = "t9a8"; seed = s 0x11407c12 0x4eab2e79 0x38b54e75 0xca9cda6d; tgt = 1590; off = 2; bounds = (1170, 1590);
    open_ms = 7604839.594; confirm_ms = 7610642.994; start = 1497; logged_final = 1460; outcome = "SHINY" };
  { name = "t13a1"; seed = s 0x1b6073ea 0x3c2daa19 0xa32bcf96 0x35739c86; tgt = 4604; off = 0; bounds = (2715, 3135);
    open_ms = 4160649.650; confirm_ms = 4167459.500; start = 4512; logged_final = 3094; outcome = "not shiny" };
  { name = "t14a1"; seed = s 0x4222b716 0x34bfebcc 0x413116e9 0x937bd0ae; tgt = 2281; off = 0; bounds = (1680, 2281);
    open_ms = 2070200.594; confirm_ms = 2075999.044; start = 2191; logged_final = 2110; outcome = "not shiny" };
]

let latios = Option.get (Bdsp_rng.Static_targets.find "latios")

let shiny_near seed t =
  let sr = SE.searcher seed latios.template ~tsv:0 ~synchronize_nature:None in
  SE.scan sr ~min_advances:(t - 60) ~max_advances:(t + 60) ~accept:(fun p -> p.shiny <> SE.Not_shiny)
  |> List.map (fun (h : SE.hit) -> h.advances - t)

let ok = function Ok x -> x | Error e -> failwith e

(* Events of a timeline within +-3 s of [at] (seconds on that timeline). *)
let near_events evs at =
  List.filter (fun (e : STL.event) -> Float.abs (e.time_seconds -. at) < 3.0) evs
  |> List.map (fun (e : STL.event) ->
         Printf.sprintf "%d%s@%+.2f" e.advance (match e.actor with STL.Npc _ -> "p" | STL.Pokemon _ -> "K") (e.time_seconds -. at))
  |> String.concat " "

let () =
  List.iter (fun a ->
    let lo, hi = a.bounds in
    let an = ok (reid ~file:(Filename.concat dir (a.name ^ "_final.jsonl")) ~seed:a.seed ~search_min:lo ~search_max:hi) in
    Printf.printf "== %s (%s) target=%d off=%+d\n" a.name a.outcome a.tgt a.off;
    Printf.printf "  final anchor adv=%d (logged %d) tick=%.4f pk=[%.2f..%.2f] t=%.1f\n"
      an.advances_to_last_blink a.logged_final an.fitted_tick_seconds an.next_pokemon_blink_min_seconds
      an.next_pokemon_blink_max_seconds an.anchor_time_ms;
    let ctx : STL.context = { npcs = 1; pokemon_models = 1; white_delay_seconds = 0.; advance_delay = 0;
      advances_after_accept = latios.advances_after_accept + a.off; tick_seconds = an.fitted_tick_seconds } in
    let c = ok (STM.confirm_counts ~context:ctx an ~start_advance:a.start ~open_t_ms:a.open_ms ~confirm_t_ms:a.confirm_ms) in
    let enc_r = c.reset + latios.advances_after_accept + a.off in
    let a_c = latios.advances_after_chamber_confirm in
    Printf.printf "  confirm at %.1fs after anchor; reset count=%d (aimed enc %d); continuous %d..%d (enc w/ A=%d: %d..%d)\n"
      ((a.confirm_ms -. an.anchor_time_ms) /. 1000.) c.reset enc_r c.chamber_low c.chamber_high a_c
      (c.chamber_low + a_c) (c.chamber_high + a_c);
    (* margins: reset timeline events near the confirm, chamber events near confirm *)
    let st = STM.state_at a.seed a.start in
    let rev = ok (STL.simulate_timeline st ~context:ctx ~duration_seconds:20.) in
    let rev = List.map (fun (e : STL.event) -> { e with advance = e.advance + a.start }) rev in
    Printf.printf "  reset events near confirm: %s\n" (near_events rev ((a.confirm_ms -. a.open_ms) /. 1000.));
    let at = (a.confirm_ms -. an.anchor_time_ms) /. 1000. in
    List.iter (fun (lbl, ph) ->
      let evs = ok (STM.chamber_events an ~first_pokemon_blink_seconds:ph ~duration_seconds:(at +. 10.)) in
      Printf.printf "  chamber(%s) near confirm: %s\n" lbl (near_events evs at))
      [ ("lo", an.next_pokemon_blink_min_seconds); ("hi", an.next_pokemon_blink_max_seconds) ];
    let ot = (a.open_ms -. an.anchor_time_ms) /. 1000. in
    let first = an.advances_to_last_blink + 1 in
    let mid = (an.next_pokemon_blink_min_seconds +. an.next_pokemon_blink_max_seconds) /. 2. in
    List.iter (fun (lbl, ph) ->
      let evs = ok (STM.chamber_events an ~first_pokemon_blink_seconds:ph ~duration_seconds:(ot +. 10.)) in
      let evs = List.map (fun (e : STL.event) -> { e with advance = e.advance + first }) evs in
      let next = List.find (fun (e : STL.event) -> e.time_seconds >= ot) evs in
      let prev = List.fold_left (fun acc (e : STL.event) -> if e.time_seconds < ot then Some e else acc) None evs in
      Printf.printf "  open %.1fs after anchor, chamber(%s): next adv at open=%d (planned start %d) window [%+.2f, %+.2f]s : %s\n"
        ot lbl next.advance a.start
        (match prev with Some p -> p.time_seconds -. ot | None -> nan) (next.time_seconds -. ot) (near_events evs ot))
      [ ("lo", an.next_pokemon_blink_min_seconds); ("mid", mid); ("hi", an.next_pokemon_blink_max_seconds) ];
    Printf.printf "  shiny offsets from target in +-60: [%s]\n%!"
      (String.concat "," (List.map string_of_int (shiny_near a.seed a.tgt))))
    atts
