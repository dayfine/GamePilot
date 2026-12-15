(* The egg RNG's pickup phase over fake game steps: the seed bump and the
   wrong seed's reset, the pond seed ID's retry, shiny and empty searches,
   the wild history, and the hatched egg's search into the pickup history
   until its newest hit is the target. *)

open Frlg_actions
module P = Egg_pickup_phase
module H = Frlg_rng.Rng_calibration_history
module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let held_seed = 0x5A0E
let pickup_seed = 0xBEF4
let pickup_advance = 3000

let target : P.target =
  {
    held_seed;
    held_advance = 1000;
    seed = pickup_seed;
    advance = pickup_advance;
    seed_values = [ 0x1111; pickup_seed; 0x2222 ];
    seed_position = 1;
    rare_candies = 0;
  }

let c0 = T.no_calibrations

let found ?(advance = 900) seed =
  Ok (Egg_seed_id.Seed { seed; hits = [ { H.seed; advance } ] })

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

let pair ?(held_delta = 0) (held : Frlg_rng.Egg_miss_search.window)
    (pickup : Frlg_rng.Egg_miss_search.window) delta :
    Frlg_rng.Egg_miss_search.hit =
  let held = st held.target_seed (held.target_advance + held_delta)
  and pickup = st pickup.target_seed (pickup.target_advance + delta) in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta;
    pickup_delta = delta;
    shiny = Normal;
  }

let obs : MS.observation =
  { nature = None; gender = Unknown; level = 7; stats = None }

(* [seeds]: what each seed ID gives (the last repeats); [deltas]: the pickup
   advance each egg search finds past the target (the last repeats; none:
   no match); [calibs] and [windows] collect each reset's calibrations and
   each search's windows. *)
let fake ?(egg = Some 3) ?(hatches = true)
    ?(hatched = Egg_held_phase.Hatched obs) ?(deltas = []) ?(held_delta = 0)
    ?(calibs = ref []) ?(windows = ref []) ?(shown = ref []) ?(log = ignore)
    ~seeds calls =
  let seed_ids = ref 0 and searches = ref 0 in
  let nth l i = List.nth l (min i (List.length l - 1)) in
  ({
     reset_and_pickup =
       (fun c ->
         calibs := c :: !calibs;
         calls := "collect" :: !calls;
         Ok ());
     end_man_lines = ignore;
     identify_seed =
       (fun () ->
         calls := "seed" :: !calls;
         incr seed_ids;
         nth seeds (!seed_ids - 1));
     return_to_man = (fun () -> calls := "back" :: !calls);
     egg_slot = (fun () -> egg);
     hatch =
       (fun ~on_steps ->
         calls := "hatch" :: !calls;
         on_steps 76;
         hatches);
     read_egg =
       (fun slot ->
         calls := Printf.sprintf "read %d" slot :: !calls;
         hatched);
     candies =
       (fun _ ->
         {
           use_rare_candy = (fun () -> false);
           read_again = (fun () -> None);
           log = ignore;
         });
     egg_search =
       (fun ~held ~pickup o ->
         incr searches;
         windows := (held, pickup, o.level) :: !windows;
         match deltas with
         | [] -> []
         | l -> [ pair ~held_delta held pickup (nth l (!searches - 1)) ]);
     indistinguishable = (fun _ -> true);
     show_counters = (fun items -> shown := items :: !shown);
     log;
   }
    : P.game_steps)

let run ?(max_attempts = 5) g = P.run g target c0 ~max_attempts

let test_hit () =
  let calls = ref [] and windows = ref [] in
  let seeds = [ found 0x1111; found pickup_seed ] in
  let g = fake ~windows ~deltas:[ 0 ] ~seeds calls in
  (match run g with
  | Ok (P.Hit_not_shiny, state) ->
      check "two attempts" (state.attempts = 2);
      check "wild history fed by both seed IDs"
        (List.length state.hist.wild.entries = 2);
      check "pickup history holds the target"
        (match state.hist.pickup.entries with
        | [ (_, s) ] -> s.seed = pickup_seed && s.advance = pickup_advance
        | _ -> false)
  | _ -> check "target hit" false);
  check "the wrong seed resets before the man"
    (List.rev !calls
    = [ "collect"; "seed"; "collect"; "seed"; "back"; "hatch"; "read 3" ]);
  match !windows with
  | [ (held, pickup, level) ] ->
      check "held window: near the saved frame"
        (held.seeds = [ held_seed ] && held.target_advance = 1000
        && held.radius = P.held_search_radius);
      check "pickup window: the target, radius 128"
        (pickup.seeds = [ pickup_seed ]
        && pickup.target_advance = pickup_advance
        && pickup.radius = 128);
      check "searched as Lv5" (level = 5)
  | _ -> check "one search" false

let test_miss_then_hit () =
  let calibs = ref [] and windows = ref [] in
  let g =
    fake ~calibs ~windows ~deltas:[ 6; 0 ] ~seeds:[ found pickup_seed ] (ref [])
  in
  (match run g with
  | Ok (P.Hit_not_shiny, state) ->
      check "the second egg hits" (state.attempts = 2);
      check "history: the miss, then the hit"
        (List.length state.hist.pickup.entries = 2)
  | _ -> check "miss then hit" false);
  (match List.rev !calibs with
  | [ first; second ] ->
      check "the first on the plan's calibrations" (first = c0);
      check "a miss six late retimes the next" (second <> first)
  | _ -> check "two resets" false);
  match List.rev !windows with
  | [ (_, p1, _); (_, p2, _) ] ->
      check "one decided hit halves the radius"
        (p1.radius = 128 && p2.radius = 64)
  | _ -> check "two searches" false

(* A saved pickup side: its decided hit times the first reset and halves the
   radius; the held frame searched stays the target's, whatever a held
   history says; each attempt's histories go to [save]. *)
let test_resume_and_save () =
  let calibs = ref [] and windows = ref [] and saved = ref [] in
  let c_saved = { c0 with seed_offset = 2. } in
  let hist : Frlg_rng.Egg_calibration_histories.t =
    {
      (Frlg_rng.Egg_calibration_histories.make c0) with
      calibrations = c_saved;
      pickup =
        {
          entries =
            [ (c_saved, H.{ seed = pickup_seed; advance = pickup_advance }) ];
        };
      held = { entries = [ (c_saved, H.{ seed = 0x7777; advance = 5 }) ] };
    }
  in
  let g =
    fake ~calibs ~windows ~deltas:[ 0 ]
      ~seeds:[ found 0x1111; found pickup_seed ]
      (ref [])
  in
  let save h = saved := h :: !saved in
  (match P.run ~hist ~save g target c0 ~max_attempts:5 with
  | Ok (P.Hit_not_shiny, _) -> ()
  | _ -> check "resumed run hits" false);
  check "the first reset timed from the saved hit"
    (match List.rev !calibs with first :: _ -> first <> c0 | [] -> false);
  (match !windows with
  | [ (held, pickup, _) ] ->
      check "held window: the target's held frame"
        (held.seeds = [ held_seed ] && held.target_advance = 1000
        && held.radius = P.held_search_radius);
      check "the saved hit halves the radius" (pickup.radius = 64)
  | _ -> check "one search" false);
  check "saved after each attempt and at the end" (List.length !saved = 2);
  check "the last save holds both pickup hits"
    (match !saved with
    | h :: _ -> List.length h.pickup.entries = 2
    | [] -> false)

(* Each search logs the reading and windows; a pair off the target held frame
   (the save missed it) is logged as such, and the pickup still calibrates. *)
let test_held_missed_log () =
  let lines = ref [] in
  let log l = lines := l :: !lines in
  let has sub =
    List.exists
      (fun l ->
        let n = String.length sub in
        let rec at i =
          i + n <= String.length l && (String.sub l i n = sub || at (i + 1))
        in
        at 0)
      !lines
  in
  let g =
    fake ~log ~held_delta:(-6) ~deltas:[ 25 ]
      ~seeds:[ found pickup_seed ]
      (ref [])
  in
  (match run ~max_attempts:1 g with
  | Ok (P.Out_of_attempts, state) ->
      check "the pickup miss is in the history"
        (state.hist.egg_uncertain.attempts <> []
        || state.hist.pickup.entries <> [])
  | _ -> check "one attempt" false);
  check "the windows logged"
    (has
       (Printf.sprintf "held %04X@1000+-8, pickup %04X@3000+-128" held_seed
          pickup_seed));
  check "the held miss logged"
    (has
       (Printf.sprintf "fits held %04X@994, not the target %04X@1000" held_seed
          held_seed));
  lines := [];
  ignore
    (run ~max_attempts:1
       (fake ~log ~deltas:[ 25 ] ~seeds:[ found pickup_seed ] (ref [])));
  check "no held warning on the target held frame" (not (has "fits held"))

let test_ends () =
  let ok g want =
    match run ~max_attempts:3 g with Ok (e, _) -> e = want | Error _ -> false
  in
  let seeds = [ found pickup_seed ] in
  check "shiny egg"
    (ok (fake ~hatched:Hatched_shiny ~seeds (ref [])) P.Hatched_shiny);
  check "out of attempts on misses"
    (ok (fake ~deltas:[ 9 ] ~seeds (ref [])) P.Out_of_attempts);
  check "pond shiny"
    (ok (fake ~seeds:[ Ok Egg_seed_id.Shiny ] (ref [])) P.Shiny_at_pond);
  check "retries until out"
    (ok (fake ~seeds:[ Ok (Egg_seed_id.Retry "x") ] (ref [])) P.Out_of_attempts);
  check "no egg" (ok (fake ~egg:None ~seeds (ref [])) P.Egg_missing);
  check "no hatch" (ok (fake ~hatches:false ~seeds (ref [])) P.Not_hatched);
  check "unread egg is an error"
    (Result.is_error
       (run (fake ~hatched:(Hatch_unread "x") ~deltas:[ 0 ] ~seeds (ref []))));
  check "a seed ID error stops"
    (Result.is_error (run (fake ~seeds:[ Error "no battle" ] (ref []))));
  check "five empty wild searches stop"
    (Result.is_error
       (run ~max_attempts:9 (fake ~seeds:[ Ok Egg_seed_id.No_match ] (ref []))));
  (* As the fork: each seed ID's match zeroes the count before the egg's
     search, so empty egg searches alone never stop the phase. *)
  check "empty egg searches run out of attempts"
    (ok (fake ~seeds (ref [])) P.Out_of_attempts)

let value label items =
  List.find_map
    (fun (c : Wire.Watch.counter) ->
      if c.label = label then Some c.value else None)
    items

(* The watch counters: the phases, the attempt out of the limit, the pickup
   target and the held frame, the seed found and the hatch's steps. *)
let test_counters () =
  let shown = ref [] in
  let seeds = [ found 0x1111; found pickup_seed ] in
  ignore (run (fake ~shown ~deltas:[ 0 ] ~seeds (ref [])));
  let all = List.rev_map (value "phase") !shown |> List.filter_map Fun.id in
  List.iter
    (fun p -> check ("phase " ^ p) (List.mem p all))
    [
      "1/7 reset";
      "2/7 timed pickup";
      "3/7 pond seed check";
      "4/7 hatch ride";
      "5/7 star check";
      "7/7 egg search";
    ];
  let last = List.hd !shown in
  check "attempt 2/5" (value "attempt" last = Some "2/5");
  check "pickup off by nothing at the hit"
    (value "pickup off by" last = Some "seed 0, adv 0");
  check "pickup target and held frame"
    (value "pickup target" last
     = Some (Printf.sprintf "seed %04X adv %d" pickup_seed pickup_advance)
    && value "held frame" last
       = Some (Printf.sprintf "seed %04X adv 1000" held_seed));
  check "target seed, one pickup hit"
    (value "last seed" last = Some (Printf.sprintf "target %04X" pickup_seed)
    && value "pickup hits" last = Some "1");
  check "hatch steps"
    (List.exists (fun i -> value "hatch steps" i = Some "76") !shown);
  let shown = ref [] in
  let seeds = [ found pickup_seed ] in
  ignore (run (fake ~shown ~hatched:Hatched_shiny ~seeds (ref [])));
  check "a shiny ends on its save"
    (value "phase" (List.hd !shown) = Some "6/7 save (shiny)")

let () =
  test_hit ();
  test_counters ();
  test_miss_then_hit ();
  test_resume_and_save ();
  test_held_missed_log ();
  test_ends ();
  print_endline "test_egg_pickup_phase: ok"
