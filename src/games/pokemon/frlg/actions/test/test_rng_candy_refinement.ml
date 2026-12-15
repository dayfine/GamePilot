(* Rng_candy_refinement.refine, the fork's Rare Candy loop on its own, on fake
   game steps: an exact reading needs no candy; one candy's Lv 51 stats leave
   one state; the last candy, a failed candy and an unread Summary stop it; a
   caller's rule of done (the egg's same seeds) stops it before any candy;
   console B's gate11 Raikou stops after one candy when no level splits its 8
   states. *)

open Frlg_actions
module R = Frlg_rng
module CR = Rng_candy_refinement

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let show_stop : CR.stop -> string = function
  | Determined -> "Determined"
  | Out_of_candies -> "Out_of_candies"
  | Candy_failed -> "Candy_failed"
  | Summary_unread -> "Summary_unread"
  | No_separating_level -> "No_separating_level"

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let plan =
  Result.get_ok
    (Static_rng.decode
       ~fallback:{ tid = Some 12345; sid = Some 54321 }
       (obj {|{"species": "zapdos", "frame_model": "switch"}|}))

let tgt = Result.get_ok (Static_rng.target plan)

let target : Rng_miss_searcher.target =
  {
    seeds = plan.seeds;
    seed_shift = plan.seed_shift;
    seed = tgt.seed;
    delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
  }

(* Zapdos from the row after the target's, 15 advances late. *)
let miss_obs ?(level = 50) ~with_stats () =
  let delays, seeds =
    Result.get_ok
      (Wild_rng_plan.seed_column_of ~seeds:plan.seeds
         ~seed_shift:plan.seed_shift)
  in
  let idx =
    Option.get
      (R.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:tgt.seed
         ~table_delay_ms:tgt.table_delay_ms)
  in
  let gen =
    R.Pokemon_generation.pokemon_of_state
      (R.Rng_state.of_seed
         ~seed:seeds.(idx + 1)
         ~advance:(tgt.advance + 15) Method1)
  in
  let db = Result.get_ok (R.Base_stats.load ()) in
  let zapdos = Option.get (R.Base_stats.find db "zapdos") in
  let stats =
    R.Base_stats.compute_stats ~base:zapdos.base ~nature:gen.nature ~ivs:gen.ivs
      ~level
  in
  {
    R.Rng_miss_search.nature = Some gen.nature;
    gender = Genderless;
    level;
    stats = (if with_stats then Some stats else None);
  }

(* Fake candies: [used] counts them; [ok] says whether one works; the reading
   after the n-th is [reading n]. *)
let fake_game_steps ?(ok = true) ~species ~used reading : CR.game_steps =
  {
    use_rare_candy =
      (fun ~slot ->
        check_eq ~show:string_of_int "candy slot" 2 slot;
        if ok then incr used;
        ok);
    read_miss =
      (fun ~slot:_ ->
        Option.map
          (fun observation : Rng_miss_calibration.summary_miss ->
            { species = Some species; observation })
          (reading !used));
  }

let searched ~species ~encounter target obs =
  let search =
    Result.get_ok (Rng_miss_searcher.load ~species ~encounter target)
  in
  let obs = Rng_miss_searcher.observed search ~levels_gained:0 obs in
  let advances_radius = R.Rolling_calibrator.advances_radius in
  (search, obs, Rng_miss_searcher.search search ~advances_radius obs)

let zapdos_search obs = searched ~species:"zapdos" ~encounter:Method1 target obs

let refine ?determined ?(max_rare_candies = 3) steps (search, obs, hits) =
  CR.refine ~log:ignore ~label:"Static RNG" ?determined
    { max_rare_candies; steps; slot = 2 }
    search obs hits

let ambiguous = miss_obs ~with_stats:false ()
let zapdos_steps = fake_game_steps ~species:"zapdos"

let check_refined name ~stop ~used ~candies_used ?hits (r : CR.refined) =
  check_eq ~show:show_stop (name ^ ": stop") stop r.stop;
  check_eq ~show:string_of_int (name ^ ": candies fed") used !candies_used;
  check_eq ~show:string_of_int (name ^ ": candies counted") used r.candies_used;
  Option.iter
    (fun n ->
      check_eq ~show:string_of_int (name ^ ": hits") n (List.length r.hits))
    hits

(* An exact reading is one state: no candy. *)
let test_determined_uses_none () =
  let used = ref 0 in
  let r =
    refine
      (zapdos_steps ~used (fun _ -> None))
      (zapdos_search (miss_obs ~with_stats:true ()))
  in
  check_refined "exact" ~stop:Determined ~used:0 ~candies_used:used ~hits:1 r

(* One candy: the Lv 51 stats leave the one state. *)
let test_candy_determines () =
  let used = ref 0 in
  let steps =
    zapdos_steps ~used (fun n ->
        Some (miss_obs ~level:(50 + n) ~with_stats:true ()))
  in
  let r = refine steps (zapdos_search ambiguous) in
  check_refined "one candy" ~stop:Determined ~used:1 ~candies_used:used ~hits:1
    r;
  check_eq ~show:string_of_int "last reading's level" 51 r.observation.level

(* Readings that never tell the states apart: the candies run out. *)
let test_out_of_candies () =
  let used = ref 0 in
  let steps =
    zapdos_steps ~used (fun n ->
        Some (miss_obs ~level:(50 + n) ~with_stats:false ()))
  in
  let r = refine ~max_rare_candies:2 steps (zapdos_search ambiguous) in
  check_refined "two candies" ~stop:Out_of_candies ~used:2 ~candies_used:used r;
  let used = ref 0 in
  let r =
    refine ~max_rare_candies:0
      (zapdos_steps ~used (fun _ -> None))
      (zapdos_search ambiguous)
  in
  check_refined "no candies" ~stop:Out_of_candies ~used:0 ~candies_used:used r

(* A failed candy keeps the hits it started with. *)
let test_failed_candy () =
  let ((_, _, first) as searched) = zapdos_search ambiguous in
  let used = ref 0 in
  let r = refine (zapdos_steps ~ok:false ~used (fun _ -> None)) searched in
  check_refined "failed candy" ~stop:Candy_failed ~used:0 ~candies_used:used
    ~hits:(List.length first) r

let test_summary_unread () =
  let ((_, _, first) as searched) = zapdos_search ambiguous in
  let fed = ref 0 in
  let r = refine (zapdos_steps ~used:fed (fun _ -> None)) searched in
  check_eq ~show:show_stop "unread: stop" Summary_unread r.stop;
  check_eq ~show:string_of_int "unread: candy fed" 1 !fed;
  check_eq ~show:string_of_int "unread: not counted" 0 r.candies_used;
  check_eq ~show:string_of_int "unread: hits kept" (List.length first)
    (List.length r.hits)

(* The caller's rule of done (the egg's same seeds) holds at once: no candy,
   though the default rule would spend one. *)
let test_caller_determined () =
  let used = ref 0 in
  let r =
    refine
      ~determined:(fun _ _ -> true)
      (zapdos_steps ~used (fun _ -> None))
      (zapdos_search ambiguous)
  in
  check_refined "caller's rule" ~stop:Determined ~used:0 ~candies_used:used r

(* Console B, gate11 attempt 2: Gentle Raikou at Lv 50 and after each candy.
   Lv 51 leaves 8 states that show the same stats through Lv 60. *)
let gentle_stats =
  [|
    (161, 93, 72, 120, 115, 120); (164, 94, 72, 122, 117, 122);
    (167, 96, 74, 124, 119, 124); (170, 98, 75, 126, 122, 126);
    (173, 100, 77, 129, 124, 129); (176, 101, 78, 131, 126, 131);
    (179, 103, 80, 133, 128, 133); (182, 105, 81, 136, 130, 136);
    (185, 107, 82, 138, 133, 138); (188, 108, 83, 140, 135, 140);
    (191, 110, 85, 143, 137, 143);
  |]
[@@ocamlformat "disable"]

let gentle level : R.Rng_miss_search.observation =
  let hp, atk, def, spa, spd, spe = gentle_stats.(level - 50) in
  {
    nature = R.Base_stats.nature_of_name "Gentle";
    gender = Genderless;
    level;
    stats = Some { hp; atk; def; spa; spd; spe };
  }

let test_no_separating_level () =
  let used = ref 0 in
  let steps =
    fake_game_steps ~species:"raikou" ~used (fun n -> Some (gentle (50 + n)))
  in
  let raikou =
    searched ~species:"raikou" ~encounter:Roamer
      {
        target with
        seed_shift = 0;
        seed = 0x5FD4;
        delay_ms = 30603;
        advance = 3602;
      }
      (gentle 50)
  in
  let r = refine ~max_rare_candies:10 steps raikou in
  check_refined "gate11 Raikou" ~stop:No_separating_level ~used:1
    ~candies_used:used ~hits:8 r

let () =
  test_determined_uses_none ();
  test_candy_determines ();
  test_out_of_candies ();
  test_failed_candy ();
  test_summary_unread ();
  test_caller_determined ();
  test_no_separating_level ();
  print_endline "test_rng_candy_refinement: ok"
