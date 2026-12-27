(* The in-game offset the misses of an Unown hunt share: the logged hunts of
   Unown_hunt_misses replayed through Rolling_calibrator.record, made-up misses
   it must not move on, and simulated hunts. A replayed miss keeps the offsets
   it implies whatever the calibrator aims with. *)

open OUnit2
open Matchers
open Frlg_rng
module M = Unown_hunt_misses
module RC = Rolling_calibrator

module Count = struct
  type t = int [@@deriving show, eq, ord]
end

let int = equal_to ~printer:string_of_int

(* The boot offset stays right: every miss lands on the target's seed. *)
let boot = 750

let sample implied : RC.sample =
  let candidates = List.map (fun i -> (float_of_int boot, i)) implied in
  {
    implied_boot_offset_ms = float_of_int boot;
    implied_ingame_offset = List.hd implied;
    candidates;
  }

let carried start saved =
  RC.carry RC.empty ~origin_boot_offset_ms:boot ~origin_ingame_offset:start
    (List.rev_map sample saved)

(* The calibration and in-game offset after one more miss. *)
let after_miss (cal, ingame) implied =
  match
    RC.record ~one_pokemon:true cal ~used_boot_offset_ms:boot
      ~used_ingame_offset:ingame ~used_csf_offset:0.0
      ~hits:(List.map (fun i -> (0, ingame - i)) implied)
  with
  | RC.Updated { state; estimate; _ } -> (state, estimate.ingame_offset)
  | Tied state -> (state, ingame)
  | Nothing_matched -> (cal, ingame)

(* The in-game offset after each miss. *)
let hunt ?(saved = []) ~start misses =
  List.fold_left
    (fun (now, offsets) miss ->
      let next = after_miss now miss in
      (next, snd next :: offsets))
    ((carried start saved, start), [])
    misses
  |> snd |> List.rev

(* Each offset a hunt moved to, with the count of misses it took. *)
let moves ~start offsets =
  List.fold_left
    (fun (used, n, moved) o ->
      (o, n + 1, if o = used then moved else (n + 1, o) :: moved))
    (start, 0, []) offsets
  |> fun (_, _, moved) -> List.rev moved

let is_moves = equal_to ~printer:[%show: (int * int) list]

let logged_tests =
  [
    ( "Viapois: eleven or more late, corrected after 5 misses, once" >:: fun _ ->
      let start = M.viapois_start in
      assert_that (moves ~start (hunt ~start M.viapois)) (is_moves [ (5, -24) ])
    );
    ( "Dilford: past another hunt's saved misses, once" >:: fun _ ->
      let start = M.dilford_start in
      assert_that
        (moves ~start (hunt ~saved:M.dilford_saved ~start M.dilford))
        (is_moves [ (7, -25) ]) );
    ( "Dilford's own misses alone name it after 3" >:: fun _ ->
      let start = M.dilford_start in
      assert_that (moves ~start (hunt ~start M.dilford)) (is_moves [ (3, -26) ])
    );
  ]

(* Misses that must leave the offset at -20. *)
let used = -20

let stays misses _ =
  assert_that (Ingame_offset_agreement.agreed ~used misses) is_none

let unmoved_tests =
  [
    "no miss" >:: stays [];
    "two misses are too few" >:: stays [ [ -33; -60 ]; [ -33; 5 ] ];
    "the same Pokémon again is one miss"
    >:: stays (List.init 5 (fun _ -> [ -33; -60 ]));
    "misses that share no offset"
    >:: stays [ [ -33; 5 ]; [ -50; 20 ]; [ -42; -3 ]; [ -70; 33 ]; [ -61; 12 ] ];
    "three that agree among as many again that do not"
    >:: stays
          [
            [ -33; 5 ];
            [ -33; -60 ];
            [ -33; 41 ];
            [ -50; 20 ];
            [ -42; 8 ];
            [ -70; 33 ];
          ];
    "runs that hold the offset in use"
    >:: stays
          (List.init 6 (fun i -> M.every_other (used - 20 - (2 * i), used + 20)));
    "a jitter about the offset in use"
    >:: stays
          [ [ -21; 7 ]; [ -18; -44 ]; [ -22; 3 ]; [ -20; -35 ]; [ -22; -60 ] ];
  ]

let moved_tests =
  [
    ( "a neighbour is no rival" >:: fun _ ->
      assert_that
        (Ingame_offset_agreement.agreed ~used
           [ [ -33; 5 ]; [ -34; 20 ]; [ -33; -3 ]; [ -34; 40 ] ])
        (is_some_and (is_between (module Count) ~low:(-34) ~high:(-33))) );
    ( "however far the offset is" >:: fun _ ->
      assert_that
        (Ingame_offset_agreement.agreed ~used
           [ [ -500; 5 ]; [ -500; -80 ]; [ -500; 41 ] ])
        (is_some_and (int (-500))) );
    ( "a lone offset counts each time" >:: fun _ ->
      assert_that
        (Ingame_offset_agreement.agreed ~used [ [ -33 ]; [ -33 ]; [ -33 ] ])
        (is_some_and (int (-33))) );
  ]

(* Landings about the aim, in advances, as often as consoles make them: one in
   twenty is anywhere within 40. *)
let jitter =
  [| -3; -2; -2; -1; -1; -1; -1; 0; 0; 0; 0; 0; 1; 1; 1; 1; 2; 2; 3 |]

let landing rng =
  let i = Random.State.int rng (Array.length jitter + 1) in
  if i < Array.length jitter then jitter.(i) else Random.State.int rng 81 - 40

(* A simulated hunt on a console that needs [truth]: each miss fits the advances
   of a logged miss's Pokémon, one of them where the attempt landed. *)
let simulated ~truth ~start shapes seed =
  let rng = Random.State.make [| seed |] in
  let pick l = List.nth l (Random.State.int rng (List.length l)) in
  let miss _ =
    let shape = pick shapes in
    let shift = truth - landing rng - pick shape in
    List.map (( + ) shift) shape
  in
  hunt ~start (List.init 25 miss)

let hunts = 100
let last offsets = List.nth offsets (List.length offsets - 1)
let near truth o = abs (o - truth) <= 2

(* How many of the simulated hunts [holds] of. *)
let count ~truth ~start shapes holds =
  List.init hunts (simulated ~truth ~start shapes)
  |> List.filter holds |> List.length

let simulated_tests =
  let truth = -22 in
  let always = List.for_all (near truth) in
  let at_end offsets = near truth (last offsets) in
  let at_least n = ge (module Count) n in
  [
    ( "a right offset is not moved away by jitter" >:: fun _ ->
      assert_that (count ~truth ~start:truth M.dilford always) (at_least 98) );
    ( "nor when the misses name long runs" >:: fun _ ->
      assert_that (count ~truth ~start:truth M.viapois always) (at_least 93) );
    ( "a wrong offset ends near the right one" >:: fun _ ->
      assert_that (count ~truth ~start:(-11) M.dilford at_end) (at_least 98) );
  ]

let () =
  run_test_tt_main
    ("in-game offset agreement"
    >::: logged_tests @ unmoved_tests @ moved_tests @ simulated_tests)
