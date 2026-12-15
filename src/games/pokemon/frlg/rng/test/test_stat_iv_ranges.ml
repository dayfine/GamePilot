(* Stat_iv_ranges against the hatched Squirtle of run
   2026-12-13-00k-egg-hatch-testing-1 (Summary frames h06/h07: IMPISH, Lv5,
   20/11/13/9/12/10), worked by hand from Squirtle's base stats
   44/48/65/50/64/43:
     HP  (88+iv)*5/100 + 15 = 20       -> (88+iv)/20 = 5   -> 12-31
     Atk (96+iv)*5/100 + 5  = 11       -> 6                -> 24-31
     Def x = (130+iv)*5/100 + 5, x*110/100 = 13 -> x = 12  -> 10-29
     SpA x = (100+iv)*5/100 + 5, x*90/100 = 9 -> x = 10, 11 -> 0-31
     SpD (128+iv)*5/100 + 5 = 12       -> 7                -> 12-31
     Spe (86+iv)*5/100 + 5  = 10       -> 5                -> 14-31 *)

open Frlg_rng

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let squirtle =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  Option.get (Base_stats.find db "squirtle")

let impish = Option.get (Base_stats.nature_of_name "Impish")

let read : Base_stats.stats =
  { hp = 20; atk = 11; def = 13; spa = 9; spd = 12; spe = 10 }

let test_hatched_squirtle () =
  let r =
    Stat_iv_ranges.of_stats ~base:squirtle.base ~nature:impish ~level:5 read
  in
  check_eq ~show:Fun.id "h07 ranges"
    "HP 12-31, Atk 24-31, Def 10-29, SpA 0-31, SpD 12-31, Spe 14-31"
    (Stat_iv_ranges.format r);
  check_eq ~show:string_of_bool "consistent" true (Stat_iv_ranges.consistent r)

(* No IV makes a Lv5 Squirtle's HP 30: a misread shows as none. *)
let test_misread () =
  let r =
    Stat_iv_ranges.of_stats ~base:squirtle.base ~nature:impish ~level:5
      { read with hp = 30 }
  in
  check_eq ~show:string_of_bool "HP 30 inconsistent" false
    (Stat_iv_ranges.consistent r);
  check_eq ~show:string_of_bool "none allows nothing" false
    (Stat_iv_ranges.allows r.hp 0)

let () =
  test_hatched_squirtle ();
  test_misread ();
  print_endline "stat_iv_ranges: all passed"
