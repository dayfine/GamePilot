(* Egg_miss_search on one egg worked by hand (an independent LCG,
   s' = s * 0x41C64E6D + 0x6073, advance n's s0 the state n + 1 steps from
   the seed):
     held seed 0x1234, advance 301: s0's high half * 100 / 0xffff = 4 < 20
       (low compatibility makes the egg); low half = s1's high half mod
       0xfffe + 1 = 0x4A38.
     pickup seed 0x5678, advance 1000, Method 1: PID 0x9BC64A38 (IMPISH,
       gender value 56 > 30: male); own IVs from s2 and s3 19/18/1/30/3/24
       (HP/Atk/Def/SpA/SpD/Spe); draws s5..s7 high half mod 6, 5, 4 =
       1, 1, 3 pick Atk, Def, SpD, from parents s8..s10 = B, B, A.
   With parent A all 0 and parent B all 31 the Lv5 Squirtle shows
   20/11/14/9/11/10. *)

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

let uniform iv : Pokemon_generation.ivs =
  { hp = iv; attack = iv; defense = iv; spatk = iv; spdef = iv; speed = iv }

let parents : Egg_search.parents =
  { parent_a = uniform 0; parent_b = uniform 31 }

let observation : Rng_miss_search.observation =
  {
    nature = Base_stats.nature_of_name "Impish";
    gender = Male;
    level = 5;
    stats = Some { hp = 20; atk = 11; def = 14; spa = 9; spd = 11; spe = 10 };
  }

let window seed target_advance : Egg_miss_search.window =
  { seeds = [ seed ]; target_seed = seed; target_advance; radius = 8 }

let search ?parents held pickup obs =
  Egg_miss_search.search ~base_stats:squirtle ~compatibility:Low ?parents
    ~tid:15287 ~sid:0 ~held ~pickup obs

let show_hit (h : Egg_miss_search.hit) = Egg_miss_search.format_hit h

let first name = function
  | [] ->
      Printf.eprintf "FAIL %s: no hit\n%!" name;
      exit 1
  | h :: _ -> h

let test_on_target () =
  let h =
    first "on target"
      (search ~parents (window 0x1234 301) (window 0x5678 1000) observation)
  in
  check_eq ~show:Fun.id "nearest is the egg"
    "held 1234@301 (+0), pickup 5678@1000 (+0) M1: PID 9BC64A38 Impish, not \
     shiny; own IVs 19/18/1/30/3/24, inherits Atk<B Def<B SpD<A"
    (show_hit h)

(* Aimed 2 advances late on the held step and 5 early on the pickup: the
   same pair, reported as -2 and +5. *)
let test_off_target () =
  let h =
    first "off target"
      (search ~parents (window 0x1234 303) (window 0x5678 995) observation)
  in
  check_eq
    ~show:(fun (a, b, p) -> Printf.sprintf "%d %d %08X" a b p)
    "distances" (-2, 5, 0x9BC64A38)
    (h.held_delta, h.pickup_delta, h.egg.pid)

(* Without the parents, the inherited Atk, Def and SpD are free: the pair
   still matches a Def the parents could not give. *)
let test_unknown_parents () =
  let obs =
    {
      observation with
      stats = Some { hp = 20; atk = 11; def = 13; spa = 9; spd = 11; spe = 10 };
    }
  in
  let near = search (window 0x1234 301) (window 0x5678 1000) obs in
  check_eq ~show:string_of_bool "matches without parents" true
    (List.exists
       (fun (h : Egg_miss_search.hit) -> h.held_delta = 0 && h.pickup_delta = 0)
       near);
  check_eq ~show:string_of_bool "not with them" false
    (List.exists
       (fun (h : Egg_miss_search.hit) -> h.held_delta = 0 && h.pickup_delta = 0)
       (search ~parents (window 0x1234 301) (window 0x5678 1000) obs))

(* The wrong gender rules the pair out at the held step. *)
let test_wrong_gender () =
  let hits =
    search ~parents (window 0x1234 301) (window 0x5678 1000)
      { observation with gender = Female }
  in
  check_eq ~show:string_of_bool "no female pair at the targets" false
    (List.exists
       (fun (h : Egg_miss_search.hit) -> h.held_delta = 0 && h.pickup_delta = 0)
       hits)

(* The pickup searched 64 advances each side: without the parents, a
   second advance (957, inheriting HP, Atk and SpD) shows the same egg;
   with them, only the egg's own advance is left (its Methods 1, 2 and 4
   share it). *)
let test_parents_narrow () =
  let wide radius : Egg_miss_search.window =
    { seeds = [ 0x5678 ]; target_seed = 0x5678; target_advance = 1000; radius }
  in
  let advances ?parents () =
    search ?parents
      {
        (wide 0) with
        seeds = [ 0x1234 ];
        target_seed = 0x1234;
        target_advance = 301;
      }
      (wide 64) observation
    |> List.map (fun (h : Egg_miss_search.hit) ->
           (h.held.advance, h.pickup.advance))
    |> List.sort_uniq compare
  in
  let show l =
    String.concat " " (List.map (fun (a, b) -> Printf.sprintf "%d/%d" a b) l)
  in
  check_eq ~show "two advances without the parents"
    [ (301, 957); (301, 1000) ]
    (advances ());
  check_eq ~show "one with them" [ (301, 1000) ] (advances ~parents ())

(* A console pickup egg (TID 15287, SID 51290; parents A
   31/26/22/28/29/29, B 25/5/4/13/3/25): five resets for held A91A advance
   600 and pickup 9177 advance 2000 each hatched a male Naive Lv5 Squirtle
   19/10/11/11/10/9. On the held frame exactly (the fork's radius 0) no
   pickup within 128 shows it; eight held advances each side find one pair,
   held 594 (the held phase's other hit) and pickup 2025: the save held 594. *)
let test_console_pickup_egg () =
  let parents : Egg_search.parents =
    {
      parent_a =
        {
          hp = 31;
          attack = 26;
          defense = 22;
          spatk = 28;
          spdef = 29;
          speed = 29;
        };
      parent_b =
        { hp = 25; attack = 5; defense = 4; spatk = 13; spdef = 3; speed = 25 };
    }
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Base_stats.nature_of_name "Naive";
      gender = Male;
      level = 5;
      stats = Some { hp = 19; atk = 10; def = 11; spa = 11; spd = 10; spe = 9 };
    }
  in
  let w seed target_advance radius : Egg_miss_search.window =
    { seeds = [ seed ]; target_seed = seed; target_advance; radius }
  in
  let pairs held_radius =
    Egg_miss_search.search ~base_stats:squirtle ~compatibility:Low ~parents
      ~tid:15287 ~sid:51290 ~held:(w 0xA91A 600 held_radius)
      ~pickup:(w 0x9177 2000 128) obs
    |> List.map (fun (h : Egg_miss_search.hit) ->
           (h.held.advance, h.pickup.advance))
    |> List.sort_uniq compare
  in
  let show l =
    String.concat " " (List.map (fun (a, b) -> Printf.sprintf "%d/%d" a b) l)
  in
  check_eq ~show "none on the held frame exactly" [] (pairs 0);
  check_eq ~show "held 594, pickup 2025 within 8" [ (594, 2025) ] (pairs 8);
  check_eq ~show "held 594 exactly: pickup 2025"
    [ (594, 2025) ]
    (Egg_miss_search.search ~base_stats:squirtle ~compatibility:Low ~parents
       ~tid:15287 ~sid:51290 ~held:(w 0xA91A 594 0) ~pickup:(w 0x9177 2000 128)
       obs
    |> List.map (fun (h : Egg_miss_search.hit) ->
           (h.held.advance, h.pickup.advance))
    |> List.sort_uniq compare)

(* Console B Pichu eggs, 2026-12-20 (TID 15287, SID 51290; Pikachu and
   Ditto, parents' IVs not given), all from a save on held 2EC0@599 with
   pickups aimed at 4AA3@10409. Each Summary shows (frames checked by eye):
   Bold 17/8/7/9/8/11, Serious 17/9/7/9/9/11, Naughty 18/9/6/9/7/11, all
   female. On the held frame alone, each egg's nearest pickup within 64 is
   +15, -23 and +49. The Serious egg searched over held +-8 and pickup +-16
   paired with held 593, pickup +15 instead, which read as a flaky nature;
   the Naughty egg over pickup +-8 matched nothing. *)
let pichu =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  Option.get (Base_stats.find db "pichu")

let pichu_nearest ~held_radius ~pickup_radius nature
    (hp, atk, def, spa, spd, spe) =
  let w seed target_advance radius : Egg_miss_search.window =
    { seeds = [ seed ]; target_seed = seed; target_advance; radius }
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Base_stats.nature_of_name nature;
      gender = Female;
      level = 5;
      stats = Some { hp; atk; def; spa; spd; spe };
    }
  in
  match
    Egg_miss_search.search ~base_stats:pichu ~compatibility:Low ~tid:15287
      ~sid:51290 ~held:(w 0x2EC0 599 held_radius)
      ~pickup:(w 0x4AA3 10409 pickup_radius)
      obs
  with
  | [] -> "none"
  | h :: _ -> Printf.sprintf "%d/%+d" h.held.advance h.pickup_delta

let test_console_pichu_eggs () =
  let near = pichu_nearest ~held_radius:0 ~pickup_radius:64 in
  check_eq ~show:Fun.id "Bold on held 599" "599/+15"
    (near "Bold" (17, 8, 7, 9, 8, 11));
  check_eq ~show:Fun.id "Serious on held 599" "599/-23"
    (near "Serious" (17, 9, 7, 9, 9, 11));
  check_eq ~show:Fun.id "Naughty on held 599" "599/+49"
    (near "Naughty" (18, 9, 6, 9, 7, 11));
  check_eq ~show:Fun.id "Serious, held +-8 and pickup +-16: held 593" "593/+15"
    (pichu_nearest ~held_radius:8 ~pickup_radius:16 "Serious"
       (17, 9, 7, 9, 9, 11));
  check_eq ~show:Fun.id "Naughty, pickup +-8: none" "none"
    (pichu_nearest ~held_radius:8 ~pickup_radius:8 "Naughty" (18, 9, 6, 9, 7, 11))

let () =
  test_console_pichu_eggs ();
  test_console_pickup_egg ();
  test_parents_narrow ();
  test_on_target ();
  test_off_target ();
  test_unknown_parents ();
  test_wrong_gender ();
  print_endline "egg_miss_search: all passed"
