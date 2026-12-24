(* The egg RNG's pickup phase over fake game steps: the seed bump and the
   wrong seed's reset, the pond seed ID's retry, shiny and empty searches,
   the wild history, and the hatched egg's search into the pickup history
   until an egg records a hit on the target. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Egg_pickup_phase
module H = Frlg_rng.Rng_calibration_history
module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings

let check name ok = assert_bool name ok
let int = assert_equal ~printer:string_of_int
let str = assert_equal ~printer:(Option.fold ~none:"None" ~some:Fun.id)
let held_seed = 0x5A0E
let pickup_seed = 0xBEF4
let pickup_advance = 3000

let target : P.target =
  {
    held_seed;
    held_advance = 1000;
    seed = pickup_seed;
    advance = pickup_advance;
    shiny_advances = [ pickup_advance ];
    seed_values = [ 0x1111; pickup_seed; 0x2222 ];
    seed_position = 1;
    rare_candies = 0;
  }

let c0 = T.no_calibrations

let found ?(advance = 900) seed =
  Ok (Egg_seed_id.Seed { seed; hits = [ { H.seed; advance } ] })

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

(* Shiny on the pickups [shiny] past the target. *)
let pair ?(held_delta = 0) ?(shiny = [ 0 ])
    (held : Frlg_rng.Egg_miss_search.window)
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
    shiny = (if List.mem delta shiny then Star else Normal);
  }

let obs : MS.observation =
  { nature = None; gender = Unknown; level = 7; stats = None }

(* [seeds]: what each seed ID gives (the last repeats); [deltas]: the pickup
   advance each egg search finds past the target (the last repeats; none:
   no match), on the held advance [held_delta] off the target (no match in a
   held window that leaves it out); [calibs] and [windows] collect each reset's calibrations and
   each search's windows. *)
let fake ?(egg = Some 3) ?(hatches = true)
    ?(hatched = Egg_held_phase.Hatched obs) ?(deltas = []) ?(held_delta = 0)
    ?shiny ?(calibs = ref []) ?(windows = ref []) ?(shown = ref [])
    ?(log = ignore) ~seeds calls =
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
       {
         use_rare_candy = (fun ~slot:_ -> false);
         read_miss = (fun ~slot:_ -> None);
       };
     egg_search =
       (fun ~held ~pickup o ->
         incr searches;
         windows := (held, pickup, o.level) :: !windows;
         match deltas with
         | [] -> []
         | _ when abs held_delta > held.radius -> []
         | l -> [ pair ~held_delta ?shiny held pickup (nth l (!searches - 1)) ]);
     indistinguishable = (fun _ -> true);
     show_counters = (fun items -> shown := items :: !shown);
     log;
   }
    : P.game_steps)

let run ?(max_attempts = 5) ?held_unverified ?(t = target) g =
  P.run ?held_unverified g t c0 ~max_attempts

let ok_state name = function
  | Ok (_, state) -> state
  | Error e -> assert_failure (name ^ ": " ^ e)

let end_of = function Ok (e, _) -> Some e | Error _ -> None

(* A wrong seed, then the target seed and a hit on the target pickup. *)
let hit =
  lazy
    (let calls = ref [] and windows = ref [] in
     let seeds = [ found 0x1111; found pickup_seed ] in
     let g = fake ~windows ~deltas:[ 0 ] ~seeds calls in
     let r = run g in
     (r, List.rev !calls, !windows))

let hit_state () =
  match Lazy.force hit with
  | (Ok (P.Hit_not_shiny, _) as r), _, _ -> ok_state "hit" r
  | _ -> assert_failure "the target pickup is hit"

let hit_window () =
  match Lazy.force hit with
  | _, _, [ w ] -> w
  | _ -> assert_failure "one search"

let hit_tests =
  [
    ("two attempts" >:: fun _ -> int 2 (hit_state ()).attempts);
    ( "the wild history fed by both seed IDs" >:: fun _ ->
      int 2 (List.length (hit_state ()).hist.wild.entries) );
    ( "the pickup history holds the target" >:: fun _ ->
      check "target"
        (match (hit_state ()).hist.pickup.entries with
        | [ (_, s) ] -> s.seed = pickup_seed && s.advance = pickup_advance
        | _ -> false) );
    ( "the wrong seed resets before the man" >:: fun _ ->
      let _, calls, _ = Lazy.force hit in
      assert_equal
        [ "collect"; "seed"; "collect"; "seed"; "back"; "hatch"; "read 3" ]
        calls );
    ( "held window: the saved frame's seed" >:: fun _ ->
      let held, _, _ = hit_window () in
      assert_equal [ held_seed ] held.seeds );
    ( "held window: the saved frame's advance" >:: fun _ ->
      let held, _, _ = hit_window () in
      int 1000 held.target_advance );
    ( "held window: the saved frame exactly first" >:: fun _ ->
      let held, _, _ = hit_window () in
      int 0 held.radius );
    ( "pickup window: the target seed" >:: fun _ ->
      let _, pickup, _ = hit_window () in
      assert_equal [ pickup_seed ] pickup.seeds );
    ( "pickup window: the target advance" >:: fun _ ->
      let _, pickup, _ = hit_window () in
      int pickup_advance pickup.target_advance );
    ( "pickup window: radius 128" >:: fun _ ->
      let _, pickup, _ = hit_window () in
      int 128 pickup.radius );
    ( "searched as Lv5" >:: fun _ ->
      let _, _, level = hit_window () in
      int 5 level );
  ]

(* A miss six late, then a hit. *)
let miss_then_hit =
  lazy
    (let calibs = ref [] and windows = ref [] in
     let g =
       fake ~calibs ~windows ~deltas:[ 6; 0 ]
         ~seeds:[ found pickup_seed ]
         (ref [])
     in
     let r = run g in
     (r, List.rev !calibs, List.rev !windows))

let miss_then_hit_state () =
  match Lazy.force miss_then_hit with
  | (Ok (P.Hit_not_shiny, _) as r), _, _ -> ok_state "miss then hit" r
  | _ -> assert_failure "miss then hit"

let two_calibs () =
  match Lazy.force miss_then_hit with
  | _, [ first; second ], _ -> (first, second)
  | _ -> assert_failure "two resets"

let two_radii () =
  match Lazy.force miss_then_hit with
  | _, _, [ (_, p1, _); (_, p2, _) ] -> (p1.radius, p2.radius)
  | _ -> assert_failure "two searches"

let miss_then_hit_tests =
  [
    ("the second egg hits" >:: fun _ -> int 2 (miss_then_hit_state ()).attempts);
    ( "history: the miss, then the hit" >:: fun _ ->
      int 2 (List.length (miss_then_hit_state ()).hist.pickup.entries) );
    ( "the first reset on the plan's calibrations" >:: fun _ ->
      check "plan's" (fst (two_calibs ()) = c0) );
    ( "a miss six late retimes the next" >:: fun _ ->
      let first, second = two_calibs () in
      check "retimed" (second <> first) );
    ("no decided hit: radius 128" >:: fun _ -> int 128 (fst (two_radii ())));
    ( "one decided hit halves the radius" >:: fun _ ->
      int 64 (snd (two_radii ())) );
  ]

(* An aim between shiny advances one before it and two after: a plain egg
   lands [deltas] past the aim, try by try. *)
let between = [ pickup_advance - 1; pickup_advance + 2 ]

let pair_run ~max_attempts deltas =
  let t = { target with shiny_advances = between } in
  let g = fake ~deltas ~seeds:[ found pickup_seed ] (ref []) in
  match run ~max_attempts ~t g with
  | Ok (end_, state) -> (end_, state.attempts)
  | Error e -> assert_failure e

let pair_tests =
  [
    ( "a plain egg on an aim that is not shiny is a miss" >:: fun _ ->
      check "tries on" (pair_run ~max_attempts:3 [ 0 ] = (P.Out_of_attempts, 3))
    );
    ( "a plain egg on the shiny advance past the aim ends the run" >:: fun _ ->
      check "ends" (pair_run ~max_attempts:3 [ 0; 2 ] = (P.Hit_not_shiny, 2)) );
    ( "a plain egg on the shiny advance before it ends the run" >:: fun _ ->
      check "ends" (pair_run ~max_attempts:3 [ -1 ] = (P.Hit_not_shiny, 1)) );
  ]

(* A saved pickup side: its decided hit times the first reset and halves the
   radius; the held frame searched stays the target's, whatever a held
   history says; each attempt's histories go to [save]. *)
let resumed =
  lazy
    (let calibs = ref [] and windows = ref [] and saved = ref [] in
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
     let r = P.run ~hist ~save g target c0 ~max_attempts:5 in
     (r, List.rev !calibs, !windows, !saved))

let resumed_window () =
  match Lazy.force resumed with
  | _, _, [ w ], _ -> w
  | _ -> assert_failure "one search"

let resume_tests =
  [
    ( "a resumed run hits" >:: fun _ ->
      let r, _, _, _ = Lazy.force resumed in
      check "hit" (end_of r = Some P.Hit_not_shiny) );
    ( "the first reset timed from the saved hit" >:: fun _ ->
      let _, calibs, _, _ = Lazy.force resumed in
      check "saved"
        (match calibs with first :: _ -> first <> c0 | [] -> false) );
    ( "held window: the target's held seed, not the saved history's" >:: fun _ ->
      let held, _, _ = resumed_window () in
      assert_equal [ held_seed ] held.seeds );
    ( "held window: the target's held advance" >:: fun _ ->
      let held, _, _ = resumed_window () in
      int 1000 held.target_advance );
    ( "the saved hit halves the radius" >:: fun _ ->
      let _, pickup, _ = resumed_window () in
      int 64 pickup.radius );
    ( "saved after each attempt and at the end" >:: fun _ ->
      let _, _, _, saved = Lazy.force resumed in
      int 2 (List.length saved) );
    ( "the last save holds both pickup hits" >:: fun _ ->
      let _, _, _, saved = Lazy.force resumed in
      match saved with
      | h :: _ -> int 2 (List.length h.pickup.entries)
      | [] -> assert_failure "a save" );
  ]

let contains sub l =
  let n = String.length sub in
  let rec at i =
    i + n <= String.length l && (String.sub l i n = sub || at (i + 1))
  in
  at 0

(* One attempt's log lines, the egg's pair [held_delta] off the held target. *)
let one_attempt_log ~held_delta =
  let lines = ref [] in
  let log l = lines := l :: !lines in
  let g =
    fake ~log ~held_delta ~deltas:[ 25 ] ~seeds:[ found pickup_seed ] (ref [])
  in
  let r = run ~max_attempts:1 g in
  (r, !lines)

let held_missed = lazy (one_attempt_log ~held_delta:(-6))

(* The held windows one egg's search used, its pair [held_delta] off. *)
let held_radii ~held_delta =
  let windows = ref [] in
  let g =
    fake ~windows ~held_delta ~deltas:[ 25 ]
      ~seeds:[ found pickup_seed ]
      (ref [])
  in
  ignore (run ~max_attempts:1 g);
  List.rev_map
    (fun ((h : Frlg_rng.Egg_miss_search.window), _, _) -> h.radius)
    !windows

let held_window_tests =
  let show l = String.concat " " (List.map string_of_int l) in
  [
    ( "a pair on the saved frame: no wider held search" >:: fun _ ->
      assert_equal ~printer:show [ 0 ] (held_radii ~held_delta:0) );
    ( "none on it: held_search_radius next" >:: fun _ ->
      assert_equal ~printer:show
        [ 0; P.held_search_radius ]
        (held_radii ~held_delta:(-6)) );
  ]

(* A pickup history of five decided hits: the radius stops at
   min_pickup_radius, not the fork's 4. *)
let floored_radius () =
  let windows = ref [] in
  let entry = (c0, H.{ seed = pickup_seed; advance = pickup_advance }) in
  let hist : Frlg_rng.Egg_calibration_histories.t =
    {
      (Frlg_rng.Egg_calibration_histories.make c0) with
      pickup = { entries = List.init P.max_history (fun _ -> entry) };
    }
  in
  let g = fake ~windows ~deltas:[ 0 ] ~seeds:[ found pickup_seed ] (ref []) in
  ignore (P.run ~hist g target c0 ~max_attempts:1);
  match !windows with
  | (_, pickup, _) :: _ -> pickup.radius
  | [] -> assert_failure "one search"

let radius_floor_tests =
  [
    ( "five hits: the pickup radius floored" >:: fun _ ->
      int P.min_pickup_radius (floored_radius ()) );
  ]

let logged sub lines = List.exists (contains sub) lines

let log_tests =
  [
    ( "a held miss: the pickup miss is kept" >:: fun _ ->
      let r, _ = Lazy.force held_missed in
      let state = ok_state "one attempt" r in
      check "kept"
        (state.hist.egg_uncertain.attempts <> []
        || state.hist.pickup.entries <> []) );
    ( "the windows logged" >:: fun _ ->
      check "logged"
        (logged
           (Printf.sprintf "held %04X@1000+-8, pickup %04X@3000+-128" held_seed
              pickup_seed)
           (snd (Lazy.force held_missed))) );
    ( "the held miss logged" >:: fun _ ->
      check "logged"
        (logged
           (Printf.sprintf "fits held %04X@994, not the target %04X@1000"
              held_seed held_seed)
           (snd (Lazy.force held_missed))) );
    ( "no held warning on the target held frame" >:: fun _ ->
      check "none"
        (not (logged "fits held" (snd (one_attempt_log ~held_delta:0)))) );
  ]

let ends_as ?(max_attempts = 3) g = end_of (run ~max_attempts g)
let target_seeds = [ found pickup_seed ]

let end_tests =
  [
    ( "a shiny egg" >:: fun _ ->
      check "shiny"
        (ends_as (fake ~hatched:Hatched_shiny ~seeds:target_seeds (ref []))
        = Some P.Hatched_shiny) );
    ( "misses run out of attempts" >:: fun _ ->
      check "out"
        (ends_as (fake ~deltas:[ 9 ] ~seeds:target_seeds (ref []))
        = Some P.Out_of_attempts) );
    ( "a pond shiny" >:: fun _ ->
      check "pond"
        (ends_as (fake ~seeds:[ Ok Egg_seed_id.Shiny ] (ref []))
        = Some P.Shiny_at_pond) );
    ( "seed ID retries run out of attempts" >:: fun _ ->
      check "out"
        (ends_as (fake ~seeds:[ Ok (Egg_seed_id.Retry "x") ] (ref []))
        = Some P.Out_of_attempts) );
    ( "no egg" >:: fun _ ->
      check "missing"
        (ends_as (fake ~egg:None ~seeds:target_seeds (ref []))
        = Some P.Egg_missing) );
    ( "no hatch" >:: fun _ ->
      check "not hatched"
        (ends_as (fake ~hatches:false ~seeds:target_seeds (ref []))
        = Some P.Not_hatched) );
    ( "an unread egg is an error" >:: fun _ ->
      check "error"
        (Result.is_error
           (run
              (fake ~hatched:(Hatch_unread "x") ~deltas:[ 0 ]
                 ~seeds:target_seeds (ref [])))) );
    ( "a seed ID error stops" >:: fun _ ->
      check "error"
        (Result.is_error (run (fake ~seeds:[ Error "no battle" ] (ref [])))) );
    ( "five empty wild searches stop" >:: fun _ ->
      check "error"
        (Result.is_error
           (run ~max_attempts:9
              (fake ~seeds:[ Ok Egg_seed_id.No_match ] (ref [])))) );
    (* As the fork: each seed ID's match zeroes the count before the egg's
       search, so empty egg searches alone never stop the phase. *)
    ( "empty egg searches run out of attempts" >:: fun _ ->
      check "out"
        (ends_as (fake ~seeds:target_seeds (ref [])) = Some P.Out_of_attempts)
    );
  ]

(* Eggs from a save [held_delta] off the frame 02 aimed at, their pickups
   [deltas] off. *)
let off_save ?t ?shiny ?(held_delta = -6) ?(deltas = [ 9 ]) ?(max_attempts = 8)
    ~held_unverified () =
  match
    run ?t ~max_attempts ~held_unverified
      (fake ?shiny ~held_delta ~deltas ~seeds:target_seeds (ref []))
  with
  | Ok (end_, state) -> (end_, state.attempts)
  | Error e -> assert_failure e

type frame = H.state = { seed : int; advance : int } [@@deriving show]

type end_ = P.end_ =
  | Hatched_shiny
  | Hit_not_shiny
  | Out_of_attempts
  | Shiny_at_pond
  | Egg_missing
  | Not_hatched
  | Held_missed of frame
[@@deriving show]

(* How the run ended, after how many attempts. *)
let ends name want got =
  name >:: fun _ ->
  assert_that (got ()) (equal_to ~printer:[%show: end_ * int] want)

let missed = Held_missed { seed = held_seed; advance = 994 }

(* A pair's two shiny advances, the aim between them not shiny. *)
let unverified_pair_tests =
  let t = { target with shiny_advances = between } in
  [
    ends "not verified, a pair's later advance off the held frame is no hit"
      (missed, 3)
      (off_save ~t ~deltas:[ 2 ] ~held_unverified:true);
    ends "not verified, a pair's earlier advance off the held frame is no hit"
      (missed, 3)
      (off_save ~t ~deltas:[ -1 ] ~held_unverified:true);
    ends "not verified, a pair's later advance on the held frame is a hit"
      (Hit_not_shiny, 1)
      (off_save ~t ~shiny:[ -1; 2 ] ~held_delta:0 ~deltas:[ 2 ]
         ~held_unverified:true);
    ends "not verified, a pair's earlier advance on the held frame is a hit"
      (Hit_not_shiny, 1)
      (off_save ~t ~shiny:[ -1; 2 ] ~held_delta:0 ~deltas:[ -1 ]
         ~held_unverified:true);
  ]

(* The first egg records the target pickup off the held frame; the second fits
   the held frame on two pickups it cannot tell apart, so records none. *)
let off_save_then_unsettled () =
  let calls = ref [] in
  let g = fake ~seeds:target_seeds calls in
  let resets () = List.length (List.filter (( = ) "collect") !calls) in
  let egg_search ~held ~(pickup : Frlg_rng.Egg_miss_search.window) _ =
    if resets () > 1 then [ pair held pickup 10; pair held pickup 40 ]
    else if held.Frlg_rng.Egg_miss_search.radius < 6 then []
    else [ pair ~held_delta:(-6) held pickup 0 ]
  in
  let g = { g with egg_search; indistinguishable = (fun _ -> false) } in
  match run ~max_attempts:2 ~held_unverified:true g with
  | Ok (end_, state) -> (end_, state.attempts)
  | Error e -> assert_failure e

(* A plain egg on the target pickup whose reading fits the held frame aimed at
   and those [others] off it. *)
let plain_hit ~others ~held_unverified () =
  let g = fake ~seeds:target_seeds (ref []) in
  let egg_search ~held ~(pickup : Frlg_rng.Egg_miss_search.window) _ =
    let fits d = abs d <= held.Frlg_rng.Egg_miss_search.radius in
    List.filter fits (0 :: others)
    |> List.map (fun held_delta -> pair ~held_delta held pickup 0)
  in
  match run ~max_attempts:2 ~held_unverified { g with egg_search } with
  | Ok (end_, state) -> (end_, state.attempts)
  | Error e -> assert_failure e

(* A plain egg that fits the target pickup, one ten past it and another held
   frame: an earlier uncertain attempt settles its history on the target. *)
let beside_the_target () =
  let entry = (c0, H.{ seed = pickup_seed; advance = pickup_advance }) in
  let empty = Frlg_rng.Egg_calibration_histories.make c0 in
  let tied : H.uncertain =
    {
      attempts = [ (c0, [ { seed = pickup_seed; advance = pickup_advance } ]) ];
    }
  in
  let hist : Frlg_rng.Egg_calibration_histories.t =
    { empty with pickup = { entries = [ entry ] }; egg_uncertain = tied }
  in
  let g = fake ~seeds:target_seeds (ref []) in
  let egg_search ~(held : Frlg_rng.Egg_miss_search.window) ~pickup _ =
    [ pair held pickup 0; pair held pickup 10 ]
    @ if held.radius < 6 then [] else [ pair ~held_delta:(-6) held pickup 40 ]
  in
  let g = { g with egg_search } in
  match P.run ~hist ~held_unverified:true g target c0 ~max_attempts:1 with
  | Ok (end_, state) -> (end_, state.attempts)
  | Error e -> assert_failure e

let unverified_save_tests =
  [
    ends "not verified, an egg that may be ten past the target is a miss"
      (Out_of_attempts, 1) beside_the_target;
    ends "not verified, a plain hit that fits one other frame names it"
      (missed, 1)
      (plain_hit ~others:[ -6 ] ~held_unverified:true);
    ends "not verified, a plain hit that fits two others goes on"
      (Out_of_attempts, 2)
      (plain_hit ~others:[ -6; 4 ] ~held_unverified:true);
    ends "verified, a plain hit ends the run whatever else it fits"
      (Hit_not_shiny, 1)
      (plain_hit ~others:[ -6 ] ~held_unverified:false);
    ends "not verified, an egg that records none is not the last one's hit"
      (Out_of_attempts, 2) off_save_then_unsettled;
    ends "not verified, every egg 6 early: ends at the third" (missed, 3)
      (off_save ~held_unverified:true);
    ends "verified, every egg 6 early: goes on" (Out_of_attempts, 8)
      (off_save ~held_unverified:false);
    ends "not verified, every egg on the frame: goes on" (Out_of_attempts, 8)
      (off_save ~held_delta:0 ~held_unverified:true);
    ends "not verified, no egg fits near: goes on" (Out_of_attempts, 8)
      (off_save ~held_delta:9 ~held_unverified:true);
    ends "not verified, two eggs 6 early: not enough" (Out_of_attempts, 2)
      (off_save ~max_attempts:2 ~held_unverified:true);
    ends "not verified, the evidence on the last attempt still ends it"
      (missed, 3)
      (off_save ~max_attempts:3 ~held_unverified:true);
    ends "not verified, the target pickup off another held frame is no hit"
      (missed, 3)
      (off_save ~deltas:[ 0 ] ~held_unverified:true);
    ends "not verified, the target pickup on the frame is a hit"
      (Hit_not_shiny, 1)
      (off_save ~held_delta:0 ~deltas:[ 0 ] ~held_unverified:true);
    ends "verified, the target pickup off another held frame: as before"
      (Hit_not_shiny, 1)
      (off_save ~deltas:[ 0 ] ~held_unverified:false);
  ]

let value label items =
  List.find_map
    (fun (c : Wire.Watch.counter) ->
      if c.label = label then Some c.value else None)
    items

(* The watch counters of a wrong seed then a hit: newest first. *)
let shown_hit =
  lazy
    (let shown = ref [] in
     let seeds = [ found 0x1111; found pickup_seed ] in
     ignore (run (fake ~shown ~deltas:[ 0 ] ~seeds (ref [])));
     !shown)

let last_shown label = value label (List.hd (Lazy.force shown_hit))

let phase_test p =
  "phase " ^ p >:: fun _ ->
  let all = List.filter_map (value "phase") (Lazy.force shown_hit) in
  check p (List.mem p all)

let counter_tests =
  List.map phase_test
    [
      "1/7 reset";
      "2/7 timed pickup";
      "3/7 pond seed check";
      "4/7 hatch ride";
      "5/7 star check";
      "7/7 egg search";
    ]
  @ [
      ("attempt 2/5" >:: fun _ -> str (Some "2/5") (last_shown "attempt"));
      ( "pickup off by nothing at the hit" >:: fun _ ->
        str (Some "seed 0, adv 0") (last_shown "pickup off by") );
      ( "the pickup target" >:: fun _ ->
        str
          (Some (Printf.sprintf "seed %04X adv %d" pickup_seed pickup_advance))
          (last_shown "pickup target") );
      ( "the held frame" >:: fun _ ->
        str
          (Some (Printf.sprintf "seed %04X adv 1000" held_seed))
          (last_shown "held frame") );
      ( "the last seed: the target" >:: fun _ ->
        str
          (Some (Printf.sprintf "target %04X" pickup_seed))
          (last_shown "last seed") );
      ("one pickup hit" >:: fun _ -> str (Some "1") (last_shown "pickup hits"));
      ( "the hatch's steps" >:: fun _ ->
        check "76"
          (List.exists
             (fun i -> value "hatch steps" i = Some "76")
             (Lazy.force shown_hit)) );
      ( "a shiny ends on its save" >:: fun _ ->
        let shown = ref [] in
        ignore
          (run
             (fake ~shown ~hatched:Hatched_shiny ~seeds:target_seeds (ref [])));
        str (Some "6/7 save (shiny)") (value "phase" (List.hd !shown)) );
    ]

let () =
  run_test_tt_main
    ("egg_pickup_phase"
    >::: hit_tests @ pair_tests @ miss_then_hit_tests @ resume_tests @ log_tests
         @ held_window_tests @ radius_floor_tests @ end_tests
         @ unverified_save_tests @ unverified_pair_tests @ counter_tests)
