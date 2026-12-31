(* Unit tests for Rng_miss_search: Method 1 and wild-encounter miss-distance
   search, expanding advance radius, and miss report
   formatting. Uses synthetic seed/delay tables and reads
   base_stats.json directly; no fakes. *)

open Frlg_rng

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let test_miss_search () =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  let scyther = Option.get (Base_stats.find db "scyther") in
  let delays = [| 30000; 30017; 30033; 30050; 30067 |] in
  let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |] in
  let target_seed_index = 2 in
  let target_advance = 1297 in

  (* Synthesize a miss at seed_index = 3 (+1 frame / +17 ms), advance = 1337 (+40 adv). *)
  let actual_seed = seeds.(3) in
  let actual_advance = 1337 in
  let state =
    Rng_state.of_seed ~seed:actual_seed ~advance:actual_advance Method1
  in
  let gen = Pokemon_generation.pokemon_of_state state in
  let computed_stats =
    Base_stats.compute_stats ~base:scyther.base ~nature:gen.nature ~ivs:gen.ivs
      ~level:25
  in
  let obs_gender : Rng_miss_search.gender =
    match
      Base_stats.gender_of_pid ~pid:gen.pid
        ~gender_threshold:scyther.gender_threshold
    with
    | Male -> Male
    | Female -> Female
    | Genderless -> Genderless
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Some gen.nature;
      gender = obs_gender;
      level = 25;
      stats = Some computed_stats;
    }
  in
  let hits =
    Rng_miss_search.search_method1 ~base_stats:scyther ~delays ~seeds
      ~target_seed_index ~target_advance obs
  in
  check_eq ~show:string_of_int "found exact hit" 1 (List.length hits);
  let h = List.hd hits in
  check_eq ~show:string_of_int "hit seed" actual_seed h.seed;
  check_eq ~show:string_of_int "hit advance" actual_advance h.advance;
  check_eq ~show:string_of_int "seed_delta_frames" 1 h.seed_delta_frames;
  check_eq ~show:string_of_int "delay_delta_ms" 17 h.delay_delta_ms;
  check_eq ~show:string_of_int "advance_delta" 40 h.advance_delta;

  let report =
    Rng_miss_search.format_miss_report ~target_seed:seeds.(target_seed_index)
      ~target_delay_ms:delays.(target_seed_index) ~target_advance hits
  in
  check_eq ~show:Fun.id "miss report"
    "RNG miss: hit seed 1169 (+1 frames / +17 ms), advance 1337 (+40 adv) [1 \
     match]"
    report;

  (* Expanding search: miss by +400 advances (> default 256) still found. *)
  let far_adv = target_advance + 400 in
  let far_gen =
    Pokemon_generation.pokemon_of_state
      (Rng_state.of_seed ~seed:seeds.(2) ~advance:far_adv Method1)
  in
  let far_stats =
    Base_stats.compute_stats ~base:scyther.base ~nature:far_gen.nature
      ~ivs:far_gen.ivs ~level:25
  in
  let far_obs : Rng_miss_search.observation =
    {
      nature = Some far_gen.nature;
      gender = Unknown;
      level = 25;
      stats = Some far_stats;
    }
  in
  let far_hits =
    Rng_miss_search.search_method1 ~base_stats:scyther ~delays ~seeds
      ~target_seed_index ~target_advance far_obs
  in
  check_eq ~show:string_of_bool "expanding search finds +400 adv" true
    (List.exists
       (fun (x : Rng_miss_search.hit) -> x.advance = far_adv)
       far_hits)

let test_search_wild () =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  let slots : Wild_encounter.slot array =
    [|
      { species = "pidgey"; min_level = 19; max_level = 22 };
      { species = "meowth"; min_level = 17; max_level = 20 };
      { species = "oddish"; min_level = 19; max_level = 22 };
      { species = "growlithe"; min_level = 18; max_level = 20 };
      { species = "pidgey"; min_level = 20; max_level = 22 };
      { species = "meowth"; min_level = 18; max_level = 20 };
      { species = "oddish"; min_level = 20; max_level = 22 };
      { species = "growlithe"; min_level = 18; max_level = 20 };
      { species = "meowth"; min_level = 19; max_level = 20 };
      { species = "growlithe"; min_level = 19; max_level = 20 };
      { species = "meowth"; min_level = 20; max_level = 20 };
      { species = "growlithe"; min_level = 20; max_level = 20 };
    |]
  in
  let delays = [| 30000; 30017; 30033; 30050; 30067 |] in
  let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |] in
  let target_seed_index = 2 in
  let target_advance = 1500 in
  let actual_seed = seeds.(3) in
  (* Find an advance where nature reroll skips multiple LCG states so that the
     post-reroll Method 1 PID advance differs from the wild encounter advance. *)
  let rec find_rerolled_adv adv =
    let state = Rng_state.of_seed ~seed:actual_seed ~advance:adv Method1 in
    let enc = Wild_encounter.pokemon_of_state state slots ~super_rod:false in
    let m1 =
      Pokemon_generation.pokemon_of_state
        (Rng_state.of_seed ~seed:actual_seed ~advance:(adv + 3) Method1)
    in
    if enc.pokemon.pid <> m1.pid then (adv, enc) else find_rerolled_adv (adv + 1)
  in
  let actual_advance, enc = find_rerolled_adv 1530 in
  let base_stats = Option.get (Base_stats.find db enc.species) in
  let computed_stats =
    Base_stats.compute_stats ~base:base_stats.base ~nature:enc.pokemon.nature
      ~ivs:enc.pokemon.ivs ~level:enc.level
  in
  let obs_gender : Rng_miss_search.gender =
    match
      Base_stats.gender_of_pid ~pid:enc.pokemon.pid
        ~gender_threshold:base_stats.gender_threshold
    with
    | Male -> Male
    | Female -> Female
    | Genderless -> Genderless
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Some enc.pokemon.nature;
      gender = obs_gender;
      level = enc.level;
      stats = Some computed_stats;
    }
  in
  let wild_hits =
    Rng_miss_search.search_wild ~slots ~super_rod:false ~species:enc.species
      ~base_stats ~delays ~seeds ~target_seed_index ~target_advance obs
  in
  check_eq ~show:string_of_bool "search_wild found hit" true (wild_hits <> []);
  let h = List.hd wild_hits in
  check_eq ~show:string_of_int "wild hit seed" actual_seed h.seed;
  check_eq ~show:string_of_int "wild hit exact advance" actual_advance h.advance;
  check_eq ~show:string_of_int "wild seed_delta_frames" 1 h.seed_delta_frames;
  check_eq ~show:string_of_int "wild advance_delta"
    (actual_advance - target_advance)
    h.advance_delta;
  (* Verify search_method1 would NOT report actual_advance due to s0..s2 +
     nature reroll skipping LCG states. *)
  let m1_hits =
    Rng_miss_search.search_method1 ~base_stats ~delays ~seeds ~target_seed_index
      ~target_advance obs
  in
  check_eq ~show:string_of_bool "search_method1 differs from exact wild advance"
    true
    (match m1_hits with [] -> true | mh :: _ -> mh.advance <> actual_advance);
  (* Method 4 wild encounter is also recovered. *)
  let m4_adv = 1525 in
  let m4_state = Rng_state.of_seed ~seed:seeds.(1) ~advance:m4_adv Method4 in
  let m4_enc =
    Wild_encounter.pokemon_of_state m4_state slots ~super_rod:false
  in
  let m4_base = Option.get (Base_stats.find db m4_enc.species) in
  let m4_stats =
    Base_stats.compute_stats ~base:m4_base.base ~nature:m4_enc.pokemon.nature
      ~ivs:m4_enc.pokemon.ivs ~level:m4_enc.level
  in
  let m4_obs : Rng_miss_search.observation =
    {
      nature = Some m4_enc.pokemon.nature;
      gender = Unknown;
      level = m4_enc.level;
      stats = Some m4_stats;
    }
  in
  let m4_hits =
    Rng_miss_search.search_wild ~slots ~super_rod:false ~species:m4_enc.species
      ~base_stats:m4_base ~delays ~seeds ~target_seed_index ~target_advance
      m4_obs
  in
  check_eq ~show:string_of_bool "search_wild recovers Method 4 encounter" true
    (List.exists
       (fun (x : Rng_miss_search.hit) ->
         x.seed = seeds.(1) && x.advance = m4_adv)
       m4_hits);
  (* 3000 advances past the target: past the default cap, inside the egg
     seed ID's 4096 (PokemonFRLG_EggRng.cpp). *)
  let far_adv = target_advance + 3000 in
  let far_enc =
    Wild_encounter.pokemon_of_state
      (Rng_state.of_seed ~seed:seeds.(2) ~advance:far_adv Method1)
      slots ~super_rod:false
  in
  let far_base = Option.get (Base_stats.find db far_enc.species) in
  let far_obs : Rng_miss_search.observation =
    {
      nature = Some far_enc.pokemon.nature;
      gender = Unknown;
      level = far_enc.level;
      stats =
        Some
          (Base_stats.compute_stats ~base:far_base.base
             ~nature:far_enc.pokemon.nature ~ivs:far_enc.pokemon.ivs
             ~level:far_enc.level);
    }
  in
  let found ?max_advances_radius () =
    Rng_miss_search.search_wild ~slots ~super_rod:false ~species:far_enc.species
      ~base_stats:far_base ~delays ~seeds ~target_seed_index ~target_advance
      ?max_advances_radius far_obs
    |> List.exists (fun (x : Rng_miss_search.hit) -> x.advance = far_adv)
  in
  check_eq ~show:string_of_bool "default cap misses 3000 away" false (found ());
  check_eq ~show:string_of_bool "a 4096 cap finds it" true
    (found ~max_advances_radius:4096 ())

(* A roaming Raikou (Lv50): only HP and 3 bits of Attack IVs, the rest 0, as
   the game's roamers keep one byte of IVs. The roaming search finds it;
   the plain Method 1 search, whose IVs differ, does not at that advance. *)
let test_search_roaming () =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  let raikou = Option.get (Base_stats.find db "raikou") in
  let delays = [| 30000; 30017; 30033; 30050; 30067 |] in
  let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |] in
  let actual_advance = 4021 in
  let state =
    Rng_state.of_seed ~seed:seeds.(1) ~advance:actual_advance Method1
  in
  let gen = Pokemon_generation.pokemon_of_state ~roaming:true state in
  check_eq ~show:string_of_int "roamer defense IV" 0 gen.ivs.defense;
  check_eq ~show:string_of_bool "roamer attack IV under 8" true
    (gen.ivs.attack < 8);
  let obs : Rng_miss_search.observation =
    {
      nature = Some gen.nature;
      gender = Genderless;
      level = 50;
      stats =
        Some
          (Base_stats.compute_stats ~base:raikou.base ~nature:gen.nature
             ~ivs:gen.ivs ~level:50);
    }
  in
  let search ~roaming =
    Rng_miss_search.search_method1 ~roaming ~base_stats:raikou ~delays ~seeds
      ~target_seed_index:2 ~target_advance:4000 obs
  in
  let found hits =
    List.exists
      (fun (h : Rng_miss_search.hit) ->
        h.seed = seeds.(1) && h.advance = actual_advance)
      hits
  in
  check_eq ~show:string_of_bool "roaming search finds the roamer" true
    (found (search ~roaming:true));
  check_eq ~show:string_of_bool "plain search misses the roamer" false
    (found (search ~roaming:false))

(* A target one row from the table's start searches one row on each side, so
   a state two rows late is out of reach, as one two rows early would be. *)
let test_centred_window () =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  let scyther = Option.get (Base_stats.find db "scyther") in
  let delays = [| 30000; 30017; 30033; 30050; 30067 |] in
  let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |] in
  let gen =
    Pokemon_generation.pokemon_of_state
      (Rng_state.of_seed ~seed:seeds.(3) ~advance:1337 Method1)
  in
  let obs : Rng_miss_search.observation =
    {
      nature = Some gen.nature;
      gender = Unknown;
      level = 25;
      stats =
        Some
          (Base_stats.compute_stats ~base:scyther.base ~nature:gen.nature
             ~ivs:gen.ivs ~level:25);
    }
  in
  let hits =
    Rng_miss_search.search_method1 ~base_stats:scyther ~delays ~seeds
      ~target_seed_index:1 ~target_advance:1297 obs
  in
  check_eq ~show:string_of_bool "rows beyond the mirrored edge are not searched"
    false
    (List.exists (fun (h : Rng_miss_search.hit) -> h.seed_index > 2) hits)

let test_gender_matches () =
  let check name obs actual expected =
    check_eq ~show:string_of_bool name expected
      (Rng_miss_search.gender_matches ~obs actual)
  in
  check "Male matches Male" Male Male true;
  check "Male rejects Female" Male Female false;
  check "Male rejects Genderless" Male Genderless false;
  check "Female matches Female" Female Female true;
  check "Female rejects Male" Female Male false;
  check "Female rejects Genderless" Female Genderless false;
  check "Genderless matches Genderless" Genderless Genderless true;
  check "Genderless matches Male (iconless Nidoran-M)" Genderless Male true;
  check "Genderless matches Female (iconless Nidoran-F)" Genderless Female true;
  check "Unknown matches Male" Unknown Male true;
  check "Unknown matches Female" Unknown Female true;
  check "Unknown matches Genderless" Unknown Genderless true

(* Un-nicknamed Nidoran-M and Nidoran-F hide Summary page 1's separate gender
   icon, so a miss observation with Genderless still matches their Route 3
   encounters, while the opposite explicit icon is rejected. *)
let test_nidoran_iconless_wild () =
  let db =
    Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
  in
  let enc_db =
    Result.get_ok
      (Encounters_database.of_json
         (Yojson.Safe.from_file "../../assets/encounter_slots_firered.json"))
  in
  let route3 =
    Option.get
      (Encounters_database.slots enc_db ~kind:"grass" ~location:"route_3")
  in
  let delays = [| 31470 |] in
  let seeds = [| 0x7E92 |] in
  let nidoran_m = Option.get (Base_stats.find db "nidoran-m") in
  let m_obs gender : Rng_miss_search.observation =
    {
      nature = Base_stats.nature_of_name "Serious";
      gender;
      level = 6;
      stats = Some { hp = 22; atk = 12; def = 11; spa = 9; spd = 11; spe = 11 };
    }
  in
  let search_m gender =
    Rng_miss_search.search_wild ~slots:route3 ~super_rod:false
      ~species:"nidoran-m" ~base_stats:nidoran_m ~delays ~seeds
      ~target_seed_index:0 ~target_advance:1607 (m_obs gender)
  in
  let m_iconless = search_m Genderless in
  check_eq ~show:string_of_bool "nidoran-m iconless finds hits" true
    (m_iconless <> []);
  let h = List.hd m_iconless in
  check_eq ~show:string_of_int "nidoran-m hit seed" 0x7E92 h.seed;
  check_eq ~show:string_of_int "nidoran-m hit advance" 1608 h.advance;
  check_eq ~show:string_of_int "nidoran-m advance_delta" 1 h.advance_delta;
  check_eq ~show:Int32.to_string "nidoran-m hit pid" 0x8A41D2B3l h.pid;
  let m_male = search_m Male in
  check_eq ~show:string_of_int "nidoran-m Male matches same advance" 1608
    (List.hd m_male).advance;
  check_eq ~show:string_of_int "nidoran-m rejects Female icon" 0
    (List.length (search_m Female));

  (* Nidoran-F (slot 10 on Route 3, 100% female, threshold 255). *)
  let nidoran_f = Option.get (Base_stats.find db "nidoran-f") in
  let rec find_nidoran_f adv =
    let state = Rng_state.of_seed ~seed:0x7E92 ~advance:adv Method1 in
    let enc = Wild_encounter.pokemon_of_state state route3 ~super_rod:false in
    if enc.species = "nidoran-f" then (adv, enc) else find_nidoran_f (adv + 1)
  in
  let f_adv, f_enc = find_nidoran_f 1607 in
  let f_stats =
    Base_stats.compute_stats ~base:nidoran_f.base ~nature:f_enc.pokemon.nature
      ~ivs:f_enc.pokemon.ivs ~level:f_enc.level
  in
  let search_f gender =
    Rng_miss_search.search_wild ~slots:route3 ~super_rod:false
      ~species:"nidoran-f" ~base_stats:nidoran_f ~delays ~seeds
      ~target_seed_index:0 ~target_advance:1607
      {
        nature = Some f_enc.pokemon.nature;
        gender;
        level = f_enc.level;
        stats = Some f_stats;
      }
  in
  let has_f_adv hits =
    List.exists
      (fun (x : Rng_miss_search.hit) -> x.seed = 0x7E92 && x.advance = f_adv)
      hits
  in
  check_eq ~show:string_of_bool "nidoran-f iconless finds hit" true
    (has_f_adv (search_f Genderless));
  check_eq ~show:string_of_bool "nidoran-f Female finds hit" true
    (has_f_adv (search_f Female));
  check_eq ~show:string_of_int "nidoran-f rejects Male icon" 0
    (List.length (search_f Male))

let expand_from_non_positive_radius =
  let open OUnit2 in
  let open Matchers in
  let int = equal_to ~printer:string_of_int in
  let bool = equal_to ~printer:string_of_bool in
  let delays = [| 30000; 30017; 30033; 30050; 30067 |] in
  let seeds = [| 0x1166; 0x1167; 0x1168; 0x1169; 0x116A |] in
  let target_seed_index = 2 and target_advance = 1297 in
  let actual_advance = target_advance + 40 in
  let scyther_obs () =
    let db =
      Result.get_ok (Base_stats.load ~path:"../../assets/base_stats.json" ())
    in
    let scyther = Option.get (Base_stats.find db "scyther") in
    let gen =
      Pokemon_generation.pokemon_of_state
        (Rng_state.of_seed ~seed:seeds.(3) ~advance:actual_advance Method1)
    in
    let stats =
      Base_stats.compute_stats ~base:scyther.base ~nature:gen.nature
        ~ivs:gen.ivs ~level:25
    in
    ( scyther,
      ({
         nature = Some gen.nature;
         gender = Unknown;
         level = 25;
         stats = Some stats;
       }
        : Rng_miss_search.observation) )
  in
  "expand_from_non_positive_radius"
  >::: [
         ( "search_method1 expands from advances_radius = 0 without looping"
         >:: fun _ ->
           let scyther, obs = scyther_obs () in
           let hits =
             Rng_miss_search.search_method1 ~base_stats:scyther ~delays ~seeds
               ~target_seed_index ~target_advance ~advances_radius:0 obs
           in
           assert_that
             (List.exists
                (fun (h : Rng_miss_search.hit) ->
                  h.seed = seeds.(3) && h.advance = actual_advance)
                hits)
             (bool true) );
         ( "search_method1 expands from negative advances_radius without looping"
         >:: fun _ ->
           let scyther, obs = scyther_obs () in
           let hits =
             Rng_miss_search.search_method1 ~base_stats:scyther ~delays ~seeds
               ~target_seed_index ~target_advance ~advances_radius:(-5) obs
           in
           assert_that
             (List.exists
                (fun (h : Rng_miss_search.hit) ->
                  h.seed = seeds.(3) && h.advance = actual_advance)
                hits)
             (bool true) );
         ( "search_wild with zero radius and zero cap checks exact advance and \
            terminates"
         >:: fun _ ->
           let db =
             Result.get_ok
               (Base_stats.load ~path:"../../assets/base_stats.json" ())
           in
           let enc_db =
             Result.get_ok
               (Encounters_database.of_json
                  (Yojson.Safe.from_file
                     "../../assets/encounter_slots_firered.json"))
           in
           let route3 =
             Option.get
               (Encounters_database.slots enc_db ~kind:"grass"
                  ~location:"route_3")
           in
           let enc =
             Wild_encounter.pokemon_of_state
               (Rng_state.of_seed ~seed:seeds.(2) ~advance:target_advance
                  Method1)
               route3 ~super_rod:false
           in
           let base_stats = Option.get (Base_stats.find db enc.species) in
           let obs : Rng_miss_search.observation =
             {
               nature = Some enc.pokemon.nature;
               gender = Unknown;
               level = enc.level;
               stats =
                 Some
                   (Base_stats.compute_stats ~base:base_stats.base
                      ~nature:enc.pokemon.nature ~ivs:enc.pokemon.ivs
                      ~level:enc.level);
             }
           in
           let exact =
             Rng_miss_search.search_wild ~slots:route3 ~super_rod:false
               ~species:enc.species ~base_stats ~delays ~seeds
               ~target_seed_index ~target_advance ~seed_radius:0
               ~advances_radius:0 ~max_advances_radius:0 obs
           in
           assert_that (List.length exact) (int 1);
           let missed =
             Rng_miss_search.search_wild ~slots:route3 ~super_rod:false
               ~species:enc.species ~base_stats ~delays ~seeds
               ~target_seed_index ~target_advance:(target_advance + 1)
               ~seed_radius:0 ~advances_radius:0 ~max_advances_radius:0 obs
           in
           assert_that (List.length missed) (int 0) );
       ]

let () =
  test_gender_matches ();
  test_miss_search ();
  test_centred_window ();
  test_search_wild ();
  test_nidoran_iconless_wild ();
  test_search_roaming ();
  OUnit2.run_test_tt_main expand_from_non_positive_radius;
  print_endline "rng_miss_search: all passed"
