(* Unit tests for Frlg_rng.Rng_uncertain_history, the port of the fork's
   update_history (voting on advance and seed): the console's ambiguous roamer
   misses replayed with
   synthetic hits, a tie, a determined single hit, all-equal hits, the
   unforced (Rare Candy) case, and the seed bump cycle. *)

open Frlg_rng
module U = Rng_uncertain_history
module MS = Rng_miss_search

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq show label actual expected =
  if actual <> expected then
    fail
      (Printf.sprintf "%s: expected %s, got %s" label (show expected)
         (show actual))

let target_seed_index = 100
let target_advance = 3602

(* A hit [seed_delta] rows and [advance_delta] advances from the target. *)
let hit ?(seed = 0xCE40) seed_delta advance_delta : MS.hit =
  {
    seed_index = target_seed_index + seed_delta;
    seed;
    delay_ms = 0;
    advance = target_advance + advance_delta;
    pid = 0l;
    seed_delta_frames = seed_delta;
    delay_delta_ms = 0;
    advance_delta;
  }

let used ?(boot = 354) ingame : U.used =
  { boot_offset_ms = boot; ingame_offset = ingame; csf_offset = 0.0 }

let show_hit (h : MS.hit) =
  Printf.sprintf "%04X%+d/%+d" h.seed h.seed_delta_frames h.advance_delta

let show_decision = function
  | U.No_hits -> "No_hits"
  | Undetermined -> "Undetermined"
  | Tie t -> Printf.sprintf "Tie(%d)" (U.length t)
  | Commit l ->
      "Commit["
      ^ String.concat "; "
          (List.map
             (fun ((u : U.used), h) ->
               Printf.sprintf "%d:%s" u.boot_offset_ms (show_hit h))
             l)
      ^ "]"

let check label actual expected = assert_eq show_decision label actual expected
let forced = U.update ~force_finish:true

(* The console's first ambiguous miss (CE40 +5 frames, -25 adv, 10 matches):
   several advances, no history: every count is 1, a tie. *)
let console_hits =
  [
    hit 5 (-25);
    hit ~seed:0xCE41 6 31;
    hit ~seed:0xCE3F 4 (-58);
    hit ~seed:0xCE44 9 77;
    hit ~seed:0xCE3D 1 (-102);
  ]

let tie_kept () =
  match forced U.empty (used (-99)) console_hits with
  | Tie t -> t
  | d -> fail ("first ambiguous miss: " ^ show_decision d)

let test_first_ambiguous_miss_ties () =
  let t = tie_kept () in
  assert_eq string_of_int "uncertain attempts" (U.length t) 1;
  assert_eq string_of_int "next seed bump" (U.seed_bump_frames t) 1

(* The second miss, one frame later (the bump), repeats -24 within 2 of the
   first's -25: that advance wins, and both attempts commit their closest hit,
   oldest first. *)
let test_second_miss_resolves () =
  let t = tie_kept () in
  let second =
    [ hit ~seed:0xCE42 7 90; hit 6 (-24); hit ~seed:0xCE3E 2 (-61) ]
  in
  check "second miss"
    (forced t (used ~boot:371 (-99)) second)
    (Commit [ (used (-99), hit 5 (-25)); (used ~boot:371 (-99), hit 6 (-24)) ])

(* Two advances each repeated once more: still a tie, kept with the others. *)
let test_tie_across_attempts () =
  let t = tie_kept () in
  match forced t (used (-99)) [ hit 5 (-25); hit ~seed:0xCE41 6 31 ] with
  | Tie t -> assert_eq string_of_int "uncertain attempts" (U.length t) 2
  | d -> fail ("tie across attempts: " ^ show_decision d)

(* A lower count's tie does not stand once a higher count follows. *)
let test_higher_count_clears_tie () =
  let t = tie_kept () in
  check "higher count after a tie"
    (forced t (used (-99))
       [ hit 2 (-200); hit 3 (-201); hit ~seed:0xCE44 9 77 ])
    (Commit
       [
         (used (-99), hit ~seed:0xCE44 9 77); (used (-99), hit ~seed:0xCE44 9 77);
       ])

(* The same advance from a seed 3 frames away is another state: no vote. *)
let test_advance_alone_is_not_enough () =
  let t = tie_kept () in
  match forced t (used (-99)) [ hit 2 (-25); hit 3 400 ] with
  | Tie t -> assert_eq string_of_int "uncertain attempts" (U.length t) 2
  | d -> fail ("advance alone: " ^ show_decision d)

let test_single_hit_commits () =
  check "one hit"
    (forced U.empty (used 0) [ hit 1 (-3) ])
    (Commit [ (used 0, hit 1 (-3)) ])

(* A determined miss resolves the uncertain ones before it. *)
let test_single_hit_resolves_history () =
  let t = tie_kept () in
  check "one hit after a tie"
    (forced t (used (-99)) [ hit 3 (-57) ])
    (Commit
       [ (used (-99), hit ~seed:0xCE3F 4 (-58)); (used (-99), hit 3 (-57)) ])

(* Hits at one advance from two seeds are two states (the C++ would commit the
   first): the miss waits. *)
let test_one_advance_many_seeds () =
  match forced U.empty (used 0) [ hit 1 4; hit ~seed:0x1234 (-2) 4 ] with
  | Tie t -> assert_eq string_of_int "uncertain attempts" (U.length t) 1
  | d -> fail ("one advance, two seeds: " ^ show_decision d)

let test_no_hits () = check "no hits" (forced U.empty (used 0) []) No_hits

let test_unforced () =
  let u = U.update ~force_finish:false U.empty (used 0) in
  check "two states, not forced" (u [ hit 1 4; hit 2 9 ]) Undetermined;
  check "all equal, not forced"
    (u [ hit 1 4; hit 1 4 ])
    (Commit [ (used 0, hit 1 4) ]);
  assert_eq string_of_bool "all_equal on another seed" false
    (U.all_equal [ hit 1 4; hit ~seed:1 1 4 ])

let test_seed_bump_cycle () =
  let rec grow t n =
    if n = 0 then t
    else
      match forced t (used 0) [ hit 0 1; hit 0 50 ] with
      | Tie t -> grow t (n - 1)
      | d -> fail ("grow: " ^ show_decision d)
  in
  let bumps =
    List.map (fun n -> U.seed_bump_frames (grow U.empty n)) [ 0; 1; 2; 3; 4; 5 ]
  in
  assert_eq
    (fun l -> String.concat "," (List.map string_of_int l))
    "bumps" bumps [ 0; 1; -1; 2; -2; 0 ]

let () =
  test_first_ambiguous_miss_ties ();
  test_second_miss_resolves ();
  test_tie_across_attempts ();
  test_higher_count_clears_tie ();
  test_advance_alone_is_not_enough ();
  test_single_hit_commits ();
  test_single_hit_resolves_history ();
  test_one_advance_many_seeds ();
  test_no_hits ();
  test_unforced ();
  test_seed_bump_cycle ();
  print_endline "test_rng_uncertain_history: ok"
