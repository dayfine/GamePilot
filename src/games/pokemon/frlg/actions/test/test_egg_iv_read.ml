(* Egg_iv_read: readings level by level pin a Squirtle's IVs; a misread
   reading is ignored; candies stop at the limit. *)

open Frlg_actions
module B = Frlg_rng.Base_stats
module MS = Frlg_rng.Rng_miss_search
module R = Frlg_rng.Stat_iv_ranges

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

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

let steps ?(misread_at = 0) () =
  let level = ref 5 and used = ref 0 in
  ( ({
       use_rare_candy =
         (fun () ->
           incr level;
           incr used;
           true);
       read_again =
         (fun () -> Some (reading ~misread:(!level = misread_at) !level));
       log = ignore;
     }
      : Egg_calibration_refine.game_steps),
    used )

let exact (r : R.t) =
  let is v = function
    | Some (x : R.range) -> x.low = v && x.high = v
    | None -> false
  in
  is ivs.hp r.hp && is ivs.attack r.attack && is ivs.defense r.defense
  && is ivs.spatk r.spatk && is ivs.spdef r.spdef && is ivs.speed r.speed

let run ?misread_at max_candies =
  let g, used = steps ?misread_at () in
  let r = Egg_iv_read.run g { base = squirtle; max_candies } (reading 5) in
  (r, !used)

let () =
  (match run 95 with
  | Some r, used ->
      check "pinned" (Egg_iv_read.pinned r && exact r);
      check "stops once pinned" (used < 95)
  | None, _ -> check "read" false);
  (match run ~misread_at:12 95 with
  | Some r, _ -> check "misread ignored" (exact r)
  | None, _ -> check "read misread" false);
  (match run 3 with
  | Some r, used -> check "limit" (used = 3 && not (Egg_iv_read.pinned r))
  | None, _ -> check "read limit" false);
  let g, _ = steps () in
  check "no nature"
    (Egg_iv_read.run g
       { base = squirtle; max_candies = 5 }
       { (reading 5) with nature = None }
    = None);
  print_endline "egg_iv_read: all passed"
