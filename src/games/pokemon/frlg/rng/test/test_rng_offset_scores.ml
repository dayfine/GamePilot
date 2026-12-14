(* Rng_offset_scores: the kernel and prior; console B's three logged roamer
   misses (gate11, 2026-12-12), searched again in the Switch seed table, whose
   first two agree by chance on +6 frames / -378 advances (the cell the vote
   committed and the third miss contradicted); and synthetic hunts with a true
   offset, which converge on it. *)

open OUnit2
open Matchers
open Frlg_rng
module OS = Rng_offset_scores

let cell frames advances : OS.cell = { frames; advances }
let show (c : OS.cell) = Printf.sprintf "(%+d fr, %+d adv)" c.frames c.advances
let is_cell c = equal_to ~printer:show c

let near (c : OS.cell) =
  matching ~msg:"within ±1 frame and ±2 advances"
    (fun (x : OS.cell) ->
      if abs (x.frames - c.frames) <= 1 && abs (x.advances - c.advances) <= 2
      then Some x
      else None)
    __

module Seconds = struct
  type t = float

  let compare = Float.compare
  let show = Printf.sprintf "%.3f s"
end

(* The simulation's kernel (±1 frame, ±2 advances), the default. *)
let simulated = OS.default_params

let unit_tests =
  [
    ( "no miss: the origin" >:: fun _ ->
      assert_that (OS.best OS.empty) (is_cell (cell 0 0)) );
    ( "the kernel: 1, 2/3, 1/3 along advances, half a frame off" >:: fun _ ->
      let k a = OS.kernel a (cell 0 0) in
      assert_that (k (cell 0 0)) (float_equal 1.0);
      assert_that (k (cell 0 3)) (float_equal 0.0);
      assert_that (k (cell 0 1)) (float_equal (2.0 /. 3.0));
      assert_that (k (cell 0 (-2))) (float_equal (1.0 /. 3.0));
      assert_that (k (cell 1 0)) (float_equal 0.5);
      assert_that (k (cell 2 0)) (float_equal 0.0) );
    ( "the same candidates again count once" >:: fun _ ->
      let m = [ cell 2 30; cell (-4) 700 ] in
      let t = OS.add (OS.add OS.empty m) (List.rev m) in
      assert_that (OS.misses t) (size_is 1) );
    ( "the same single candidate again counts each time" >:: fun _ ->
      let m = [ cell 0 (-11) ] in
      let t = OS.add (OS.add (OS.add OS.empty m) m) m in
      assert_that (OS.misses t) (size_is 3) );
    ( "repeated single-state misses outscore an earlier pair" >:: fun _ ->
      let t =
        List.fold_left OS.add OS.empty
          [
            [ cell 0 (-22) ];
            [ cell 0 (-22) ];
            [ cell 0 (-11) ];
            [ cell 0 (-11) ];
            [ cell 0 (-11) ];
          ]
      in
      assert_that (OS.best t) (is_cell (cell 0 (-11))) );
    ( "one miss with one state: that state" >:: fun _ ->
      let t = OS.add OS.empty [ cell 4 (-250) ] in
      assert_that (OS.best t) (is_cell (cell 4 (-250))) );
    ( "a miss that matched nothing changes nothing" >:: fun _ ->
      assert_that (OS.misses (OS.add OS.empty [])) is_empty );
    ( "a candidate implies the aim moved back by the miss" >:: fun _ ->
      assert_that
        (OS.implied ~aimed:(cell 1 0) ~frames_late:(-6) ~advances_late:380)
        (is_cell (cell 7 (-380))) );
    ( "two agreeing misses beat one lone state" >:: fun _ ->
      let t =
        List.fold_left OS.add OS.empty
          [ [ cell 9 900; cell 2 30 ]; [ cell (-5) 100; cell 2 31 ] ]
      in
      assert_that (OS.best t) (is_cell (cell 2 30)) );
  ]

(* Console B: the switch seed table's Mono / Help / A column, Raikou. *)
let seeds_path = "../../assets/rng_seeds_switch_fr_eng.json"
let base_stats_path = "../../assets/base_stats.json"
let column = "Mono / Help / A"

let table () =
  let db =
    Result.get_ok (Seeds_database.of_json (Yojson.Safe.from_file seeds_path))
  in
  let c =
    List.find (fun (c : Seeds_database.column) -> c.name = column) db.columns
  in
  (db.delays, c.seeds)

let raikou () =
  let db = Result.get_ok (Base_stats.load ~path:base_stats_path ()) in
  Option.get (Base_stats.find db "raikou")

type attempt = {
  seed : int;
  delay_ms : int;
  advance : int;
  aimed : OS.cell;  (** From the start (624 ms, -90 adv), seed bump included. *)
  nature : string;
  stats : Base_stats.stats;  (** The Summary at Lv 50, before any candy. *)
}

let stats hp atk def spa spd spe : Base_stats.stats =
  { hp; atk; def; spa; spd; spe }

(* Attempt 2 used the vote's +1 frame seed bump; attempt 3 aimed at the
   committed +100 ms / -378 adv. *)
let console_b =
  [
    { seed = 0x5FD4; delay_ms = 30603; advance = 3602; aimed = cell 0 0;
      nature = "Jolly"; stats = stats 150 91 80 108 105 132 };
    { seed = 0x5FD4; delay_ms = 30603; advance = 3602; aimed = cell 1 0;
      nature = "Gentle"; stats = stats 161 93 72 120 115 120 };
    { seed = 0xF492; delay_ms = 31205; advance = 3758; aimed = cell 6 (-378);
      nature = "Lax"; stats = stats 163 91 88 120 94 120 };
  ]
[@@ocamlformat "disable"]

let candidates ~delays ~seeds ~base_stats a =
  let target_seed_index =
    Option.get
      (Rng_miss_search.find_seed_index ~delays ~seeds ~seed:a.seed
         ~table_delay_ms:a.delay_ms)
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Base_stats.nature_of_name a.nature;
      gender = Genderless;
      level = 50;
      stats = Some a.stats;
    }
  in
  Rng_miss_search.search_method1 ~roaming:true ~base_stats ~delays ~seeds
    ~target_seed_index ~target_advance:a.advance
    ~advances_radius:Rolling_calibrator.advances_radius obs
  |> List.map (fun (h : Rng_miss_search.hit) ->
         OS.implied ~aimed:a.aimed ~frames_late:h.seed_delta_frames
           ~advances_late:h.advance_delta)

let console_b_tests =
  let delays, seeds = table () in
  let base_stats = raikou () in
  let misses = List.map (candidates ~delays ~seeds ~base_stats) console_b in
  let scores = List.fold_left OS.add OS.empty misses in
  [
    ( "each miss matches as many states as the simulation's search" >:: fun _ ->
      assert_that (List.map List.length misses) (equal_to [ 25; 20; 39 ]) );
    ( "with a frame's slip, attempts 1 and 2 share the committed cell"
    >:: fun _ ->
      let shares m =
        List.exists
          (fun c -> OS.kernel ~params:simulated c (cell 6 (-378)) > 0.0)
          m
      in
      assert_that (List.map shares misses) (equal_to [ true; true; false ]) );
    ( "the three misses do not settle on +6 frames / -378 adv" >:: fun _ ->
      let best = OS.best scores in
      assert_that best (not_ (near (cell 6 (-378))));
      assert_that best (not_ (near (cell 7 (-380)))) );
    ( "their best offset now" >:: fun _ ->
      assert_that (OS.best scores) (is_cell (cell 1 (-126))) );
    ( "gate12's repeat of attempt 3 (same aim, same Raikou) adds nothing"
    >:: fun _ ->
      let again = List.nth misses 2 in
      assert_that (OS.misses (OS.add scores again)) (size_is 3) );
  ]

(* A synthetic hunt: the console needs [truth]; each miss lands where the aim
   misses it by, give or take [jitter] advances, among [decoys] other states
   the reading also matches, up to 15 rows and 1024 advances away. *)
let decoys = 12
let rows = 15
let reach = 1024

let hunt ?params ~seed ~jitter ~attempts truth =
  let rng = Random.State.make [| seed |] in
  let signed r = Random.State.int rng ((2 * r) + 1) - r in
  let miss (aimed : OS.cell) =
    let real =
      OS.implied ~aimed
        ~frames_late:(aimed.frames - truth.OS.frames)
        ~advances_late:(aimed.advances - truth.advances + signed jitter)
    in
    let decoy _ =
      OS.implied ~aimed ~frames_late:(signed rows) ~advances_late:(signed reach)
    in
    real :: List.init decoys decoy
  in
  let rec go t n =
    if n = 0 then t else go (OS.add t (miss (OS.best ?params t))) (n - 1)
  in
  OS.best ?params (go OS.empty attempts)

let hunt_tests =
  let truth = cell (-6) 379 in
  [
    ( "no jitter: on the true offset within 4 misses" >:: fun _ ->
      List.iter
        (fun seed ->
          assert_that (hunt ~seed ~jitter:0 ~attempts:4 truth) (is_cell truth))
        [ 1; 2; 3; 4; 5 ] );
    ( "±1 advance of jitter: within the kernel after 12 misses" >:: fun _ ->
      List.iter
        (fun seed ->
          assert_that (hunt ~seed ~jitter:1 ~attempts:12 truth) (near truth))
        [ 1; 2; 3; 4; 5 ] );
    ( "±2 advances of jitter: within the kernel after 12 misses" >:: fun _ ->
      List.iter
        (fun seed ->
          assert_that (hunt ~seed ~jitter:2 ~attempts:12 truth) (near truth))
        [ 1; 2; 3; 4; 5 ] );
    ( "50 misses of 446 states each: the best in under 10 s" >:: fun _ ->
      let rng = Random.State.make [| 9 |] in
      let miss _ =
        List.init 446 (fun _ ->
            cell
              (Random.State.int rng 31 - 15)
              (Random.State.int rng 2049 - 1024))
      in
      let t = List.fold_left OS.add OS.empty (List.init 50 miss) in
      let start = Sys.time () in
      ignore (OS.best t : OS.cell);
      assert_that (Sys.time () -. start) (lt (module Seconds) 10.0) );
  ]

(* An aim a miss left unchanged would land on the same Raikou: the next
   attempt times another target (Rolling_calibrator.exclusions_after_miss). *)
let aim_tests =
  let after est =
    Rolling_calibrator.exclusions_after_miss
      ~excluded:[ (1, 2) ]
      ~target:(0xF492, 3758) ~used_boot_offset_ms:724 ~used_ingame_offset:(-468)
      est
  in
  let estimate boot ingame : Rolling_calibrator.estimate =
    {
      boot_offset_ms = boot;
      ingame_offset = ingame;
      csf_offset = 0.0;
      sample_count = 1;
    }
  in
  [
    ( "unchanged aim: the missed target excluded" >:: fun _ ->
      assert_that
        (after (Some (estimate 724 (-468))))
        (equal_to [ (0xF492, 3758); (1, 2) ]) );
    ( "nothing matched: the missed target excluded" >:: fun _ ->
      assert_that (after None) (equal_to [ (0xF492, 3758); (1, 2) ]) );
    ( "a moved aim keeps the target" >:: fun _ ->
      assert_that (after (Some (estimate 741 (-468)))) (equal_to [ (1, 2) ]) );
  ]

let () =
  run_test_tt_main
    ("rng_offset_scores"
    >::: unit_tests @ console_b_tests @ hunt_tests @ aim_tests)
