(* Unit tests for Rng_miss_refine (the fork's all_indistinguishable and the
   narrowing its update_filters gives): a nature-only Lv 50 reading of a
   Method 1 Zapdos matches many states; its Lv 51 stats keep the true one;
   the same state twice is indistinguishable, distinct states are not. *)

open Frlg_rng
module MS = Rng_miss_search

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let db = Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
let zapdos = Option.get (Base_stats.find db "zapdos")
let delays = [| 30000; 30017; 30033; 30050; 30067 |]
let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |]
let generator = Rng_miss_refine.Stationary { roaming = false }

let truth =
  Pokemon_generation.pokemon_of_state
    (Rng_state.of_seed ~seed:seeds.(3) ~advance:1337 Method1)

let reading ~level ~with_stats : MS.observation =
  let stats =
    Base_stats.compute_stats ~base:zapdos.base ~nature:truth.nature
      ~ivs:truth.ivs ~level
  in
  {
    nature = Some truth.nature;
    gender = Genderless;
    level;
    stats = (if with_stats then Some stats else None);
  }

let hits =
  MS.search_method1 ~base_stats:zapdos ~delays ~seeds ~target_seed_index:2
    ~target_advance:1297
    (reading ~level:50 ~with_stats:false)

let () =
  check_eq ~show:string_of_bool "nature-only reading is ambiguous" true
    (List.length hits > 1);
  check_eq ~show:string_of_bool "distinct states are distinguishable" false
    (Rng_miss_refine.indistinguishable generator ~base_stats:zapdos
       (reading ~level:50 ~with_stats:false)
       hits);
  let refined =
    Rng_miss_refine.refine generator ~base_stats:zapdos
      (reading ~level:51 ~with_stats:true)
      hits
  in
  check_eq ~show:string_of_bool "the true state survives" true
    (List.exists
       (fun (h : MS.hit) -> h.seed = seeds.(3) && h.advance = 1337)
       refined);
  check_eq ~show:string_of_bool "fewer states" true
    (List.length refined < List.length hits);
  let one = List.hd hits in
  check_eq ~show:string_of_bool "one state twice" true
    (Rng_miss_refine.indistinguishable generator ~base_stats:zapdos
       (reading ~level:50 ~with_stats:false)
       [ one; one ]);
  let origins =
    Rng_miss_refine.origins generator ~base_stats:zapdos
      (reading ~level:51 ~with_stats:true)
      hits
  in
  check_eq ~show:string_of_int "one origin for each Method 1 state left"
    (List.length refined) (List.length origins);
  check_eq ~show:string_of_bool "the true state's origin has its IVs" true
    (List.exists
       (fun (o : Rng_miss_refine.origin) ->
         o.hit.advance = 1337 && o.rng_method = Method1
         && o.pokemon.ivs = truth.ivs)
       origins);
  print_endline "test_rng_miss_refine: ok"
