(* Egg_iv_read: readings level by level pin a Squirtle's IVs; a misread
   reading is ignored; candies stop at the limit; a reading with no nature is
   no read. *)

open OUnit2
open Matchers
open Frlg_actions
module B = Frlg_rng.Base_stats
module MS = Frlg_rng.Rng_miss_search
module R = Frlg_rng.Stat_iv_ranges

let squirtle : B.stats =
  { hp = 44; atk = 48; def = 65; spa = 50; spd = 64; spe = 43 }

let ivs : Frlg_rng.Pokemon_generation.ivs =
  { hp = 17; attack = 3; defense = 30; spatk = 12; spdef = 25; speed = 8 }

(* Modest (15): +SpA, -Atk. *)
let nature = 15

let reading ?(misread = false) level : MS.observation =
  let s = B.compute_stats ~base:squirtle ~nature ~ivs ~level in
  let s = if misread then { s with hp = s.hp + 7 } else s in
  { nature = Some nature; gender = Unknown; level; stats = Some s }

(* Fake candies: each levels the egg from 5; the reading at [misread_at] is
   off by 7 HP. *)
let fake_game_steps ?(misread_at = 0) ~used () : Rng_candy_refinement.game_steps
    =
  {
    use_rare_candy =
      (fun ~slot:_ ->
        incr used;
        true);
    read_miss =
      (fun ~slot:_ ->
        let level = 5 + !used in
        Some
          {
            species = None;
            observation = reading ~misread:(level = misread_at) level;
          });
  }

let run ?misread_at ?(first = reading 5) max_rare_candies =
  let used = ref 0 in
  let steps = fake_game_steps ?misread_at ~used () in
  let r =
    Egg_iv_read.run ~log:ignore
      { max_rare_candies; steps; slot = 6 }
      ~base:squirtle first
  in
  (r, !used)

(* Each stat pinned to the Squirtle's own IV. *)
let range v = Some { R.low = v; high = v }

let exact : R.t =
  {
    hp = range ivs.hp;
    attack = range ivs.attack;
    defense = range ivs.defense;
    spatk = range ivs.spatk;
    spdef = range ivs.spdef;
    speed = range ivs.speed;
  }

let ivs_of = equal_to ~printer:R.format
let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let plenty = lazy (run 95)
let limited = lazy (run 3)

let tests =
  [
    ( "enough candies pin every IV" >:: fun _ ->
      assert_that (fst (Lazy.force plenty)) (is_some_and (ivs_of exact)) );
    ( "the read stops once pinned" >:: fun _ ->
      assert_that (snd (Lazy.force plenty)) (lt (module Int_ord) 95) );
    ( "a misread reading is ignored" >:: fun _ ->
      assert_that (fst (run ~misread_at:12 95)) (is_some_and (ivs_of exact)) );
    ( "three candies at most" >:: fun _ ->
      assert_that (snd (Lazy.force limited)) (int 3) );
    ( "three candies leave the IVs unpinned" >:: fun _ ->
      assert_that
        (Option.map Egg_iv_read.pinned (fst (Lazy.force limited)))
        (is_some_and (bool false)) );
    ( "a first reading with no nature is no read" >:: fun _ ->
      assert_that
        (fst (run ~first:{ (reading 5) with nature = None } 5))
        is_none );
  ]

let () = run_test_tt_main ("egg_iv_read" >::: tests)
