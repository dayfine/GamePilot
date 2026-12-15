(* The egg RNG's pond seed ID over fake game steps and the real pond search:
   the fork's order (walk, wait, Sweet Scent, estimate, catch, search); an
   exact reading needs no Rare Candy; an ambiguous one is narrowed by the
   shared candy loop until one seed is left; the catch's ends; the pond walks'
   holds. *)

open OUnit2
open Matchers
open Frlg_actions
module Id = Egg_seed_id
module Steps = Egg_seed_id_steps
module MS = Frlg_rng.Rng_miss_search
module R = Frlg_rng
module H = Frlg_rng.Rng_calibration_history

type outcome = Id.outcome =
  | Seed of { seed : int; hits : H.state list }
  | Shiny
  | Retry of string
  | No_match

let pp_state fmt (s : H.state) = Format.fprintf fmt "%04X/%d" s.seed s.advance

let show_outcome = function
  | Seed { seed; hits } ->
      Format.asprintf "Seed %04X [%a]" seed
        (Format.pp_print_list ~pp_sep:Format.pp_print_space pp_state)
        hits
  | Shiny -> "Shiny"
  | Retry why -> "Retry " ^ why
  | No_match -> "No_match"

let show_result = function
  | Ok o -> "Ok " ^ show_outcome o
  | Error e -> "Error " ^ e

module Int_ord = struct
  type t = int

  let compare = Int.compare
  let show = string_of_int
end

let switch = R.Rng_timings.switch
let seeds = Wild_rng_plan.default_seeds_for_model "switch"

let delays, seed_column =
  Result.get_ok (Wild_rng_plan.seed_column_of ~seeds ~seed_shift:0)

(* The held seed: a row with five rows each side. *)
let row = 40
let target_advance = 2000

let target : Rng_miss_searcher.target =
  {
    seeds;
    seed_shift = 0;
    seed = seed_column.(row);
    delay_ms = delays.(row);
    advance = target_advance;
  }

(* The pond's Pokémon the console landed on: the target's seed, 150 advances
   late. *)
let landed =
  let slots = Result.get_ok (Steps.pond_slots ()) in
  R.Wild_encounter.pokemon_of_state
    (R.Rng_state.of_seed ~seed:target.seed ~advance:(target_advance + 150)
       Method1)
    slots ~super_rod:false

let species = landed.species
let db = Result.get_ok (R.Base_stats.load ())
let base = (Option.get (R.Base_stats.find db species)).base

(* Its Summary after [candies] Rare Candies; [stats]: whether they read. *)
let reading ?(stats = true) candies : MS.observation =
  let level = landed.level + candies in
  {
    nature = Some landed.pokemon.nature;
    gender = Unknown;
    level;
    stats =
      (if stats then
         Some
           (R.Base_stats.compute_stats ~base ~nature:landed.pokemon.nature
              ~ivs:landed.pokemon.ivs ~level)
       else None);
  }

let real_search = Result.get_ok (Steps.search ~log:ignore target)

let caught ?(stats = true) () =
  Id.Caught
    {
      slot = 5;
      reading = { species = Some species; observation = reading ~stats 0 };
    }

(* Each call noted in order; a candy works while [candy_ok] says so for its
   number, and the Summary after it reads the next level. *)
let fake ?(catch = caught ()) ?(surfed = true) ?(scent = true)
    ?(candy_ok = fun _ -> true) calls =
  let candies = ref 0 in
  let note c = calls := c :: !calls in
  let candy_steps ~species : Rng_candy_refinement.game_steps =
    {
      use_rare_candy =
        (fun ~slot ->
          note (Printf.sprintf "candy %s %d" species slot);
          incr candies;
          candy_ok !candies);
      read_miss =
        (fun ~slot:_ ->
          note "read";
          Some { species = Some species; observation = reading !candies });
    }
  in
  ({
     walk_to_pond =
       (fun () ->
         note "walk";
         surfed);
     rng_wait = (fun () -> note "wait");
     sweet_scent =
       (fun () ->
         note "scent";
         scent);
     elapsed_ms =
       (fun () ->
         note "clock";
         0.);
     catch =
       (fun () ->
         note "catch";
         catch);
     candy_steps;
     log = ignore;
   }
    : Id.game_steps)

let run ?(search = real_search) ?(max_rare_candies = 5) g =
  Id.run g search switch ~advances:target_advance ~max_rare_candies

let candies_fed calls =
  List.filter (String.starts_with ~prefix:"candy ") !calls |> List.length

let seed_is seed =
  is_ok_and_holds
    (matching ~msg:"a seed"
       (function Seed { seed; _ } -> Some seed | _ -> None)
       (equal_to ~printer:(Printf.sprintf "%04X") seed))

(* The first search's hits for an unread-stats reading. *)
let ambiguous_hits () =
  snd
    (Option.get
       (real_search ~species ~estimate:target_advance (reading ~stats:false 0)))

let estimate_tests =
  [
    ( "1000 ms on the Switch: 2 advances a frame at 60 fps" >:: fun _ ->
      assert_that
        (Id.advances_estimate switch ~advances:500 ~elapsed_ms:1000.)
        (is_between (module Int_ord) ~low:619 ~high:620) );
    ( "the radius doubles three times" >:: fun _ ->
      assert_that Id.max_advances_radius (equal_to ~printer:string_of_int 32768)
    );
    ( "same seeds: none, one, or all on one seed" >:: fun _ ->
      let hit seed advance : MS.hit =
        {
          seed_index = 0;
          seed;
          delay_ms = 0;
          advance;
          pid = 0l;
          seed_delta_frames = 0;
          delay_delta_ms = 0;
          advance_delta = 0;
        }
      in
      assert_that
        [
          Id.same_seeds [];
          Id.same_seeds [ hit 1 2 ];
          Id.same_seeds [ hit 1 2; hit 1 9 ];
          Id.same_seeds [ hit 1 2; hit 3 2 ];
        ]
        (elements_are
           [ equal_to true; equal_to true; equal_to true; equal_to false ]) );
  ]

let seed_tests =
  [
    ( "an exact reading: the landed seed, no candy, the fork's order"
    >:: fun _ ->
      let calls = ref [] in
      assert_that (run (fake calls)) (seed_is target.seed);
      assert_that (List.rev !calls)
        (equal_to ~printer:(String.concat ", ")
           [ "walk"; "wait"; "scent"; "clock"; "catch" ]) );
    ( "unread stats span seeds: candies on the caught slot narrow to the \
       landed seed"
    >:: fun _ ->
      assert_that
        (List.map (fun (h : MS.hit) -> h.seed) (ambiguous_hits ())
        |> List.sort_uniq compare |> List.length)
        (gt (module Int_ord) 1);
      let calls = ref [] in
      assert_that
        (run (fake ~catch:(caught ~stats:false ()) calls))
        (seed_is target.seed);
      assert_that (candies_fed calls)
        (is_between (module Int_ord) ~low:1 ~high:5);
      assert_that
        (List.filter (String.starts_with ~prefix:"candy ") !calls)
        (each (equal_to ("candy " ^ species ^ " 5"))) );
    ( "no candies: the nearest hit's seed" >:: fun _ ->
      let calls = ref [] in
      let nearest = (List.hd (ambiguous_hits ())).seed in
      assert_that
        (run ~max_rare_candies:0 (fake ~catch:(caught ~stats:false ()) calls))
        (seed_is nearest);
      assert_that (candies_fed calls) (equal_to ~printer:string_of_int 0) );
    ( "a failed candy decides on the hits before it" >:: fun _ ->
      let calls = ref [] in
      let nearest = (List.hd (ambiguous_hits ())).seed in
      assert_that
        (run
           (fake ~catch:(caught ~stats:false ())
              ~candy_ok:(fun _ -> false)
              calls))
        (seed_is nearest);
      assert_that (candies_fed calls) (equal_to ~printer:string_of_int 1) );
  ]

let ends ?catch ?surfed ?scent ?search () =
  run ?search (fake ?catch ?surfed ?scent (ref []))

let end_tests =
  let is expected = equal_to ~printer:show_result expected in
  [
    ( "no hits: no match" >:: fun _ ->
      let none ~species:_ ~estimate:_ _ = None in
      assert_that (ends ~search:none ()) (is (Ok No_match)) );
    ( "no battle: retry" >:: fun _ ->
      assert_that
        (ends ~catch:Id.No_battle ())
        (is (Ok (Retry "catch_wild_for_seed_id(): Failed to trigger battle")))
    );
    ( "no Surf question: retry" >:: fun _ ->
      assert_that (ends ~surfed:false ())
        (is (Ok (Retry "Failed to detect surf dialog"))) );
    ( "no Sweet Scent: an error" >:: fun _ ->
      assert_that (ends ~scent:false ()) is_error );
    ( "a shiny stops" >:: fun _ ->
      assert_that (ends ~catch:Id.Shiny_wild ()) (is (Ok Shiny)) );
    ( "not caught: retry" >:: fun _ ->
      assert_that (ends ~catch:(Id.Not_caught "x") ()) (is (Ok (Retry "x"))) );
    ( "species unread: retry" >:: fun _ ->
      let unread =
        Id.Caught
          { slot = 5; reading = { species = None; observation = reading 0 } }
      in
      assert_that (ends ~catch:unread ())
        (is (Ok (Retry "the caught Pokémon's species did not read"))) );
  ]

let total legs =
  List.fold_left (fun a (l : Egg_pond_walk.leg) -> a + l.hold_ms) 0 legs

let walk_tests =
  let ms n = equal_to ~printer:string_of_int n in
  [
    ( "door to pond" >:: fun _ ->
      assert_that (total Egg_pond_walk.daycare_to_pond) (ms 3040) );
    ( "man to pond" >:: fun _ ->
      assert_that (total Egg_pond_walk.daycare_man_to_pond) (ms 2020) );
    ( "pond to man" >:: fun _ ->
      assert_that (total Egg_pond_walk.pond_to_daycare_man) (ms 2680) );
    ( "a press per leg" >:: fun _ ->
      assert_that
        (Egg_pond_walk.presses Egg_pond_walk.daycare_to_pond)
        (size_is 3) );
    ( "surf: nine Down and A taps in 10 s" >:: fun _ ->
      assert_that Egg_pond_walk.surf_presses (size_is 18) );
    ( "Sweet Scent from the last member, and the third from last" >:: fun _ ->
      assert_that
        [
          Sweet_scent_use.up_presses ~from_last:0;
          Sweet_scent_use.up_presses ~from_last:2;
        ]
        (elements_are [ ms 2; ms 4 ]) );
  ]

let () =
  run_test_tt_main
    ("egg_seed_id" >::: estimate_tests @ seed_tests @ end_tests @ walk_tests)
