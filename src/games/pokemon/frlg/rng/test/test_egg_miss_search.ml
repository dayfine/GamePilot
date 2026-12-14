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

let () =
  test_parents_narrow ();
  test_on_target ();
  test_off_target ();
  test_unknown_parents ();
  test_wrong_gender ();
  print_endline "egg_miss_search: all passed"
