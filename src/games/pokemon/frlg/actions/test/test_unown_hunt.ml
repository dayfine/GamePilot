(* The Unown hunt's letter: --options letter narrowing the target search in
   Monean Chamber (A and ?), and the letter of a caught one read from its
   Summary, on the shiny A caught on the Switch (seed 7458, advance 3009), also
   through the live steps on a scripted Summary. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Frlg_rng
module L = Frlg_rng.Unown_letter
module S = Frlg_overworld_fixtures.Scripted_screen
module Party = Frlg_overworld_fixtures.Scripted_party

type reading = Unown_catch.reading =
  | Letter of L.t
  | Letters_disagree of L.t list
  | Unknown of string

let get = function Ok v -> v | Error e -> assert_failure e
let some = function Some v -> v | None -> assert_failure "expected a value"
let text = equal_to ~printer:Fun.id
let letter s = some (L.of_string s)
let options l = Run_options.set Run_options.none "letter" l

let decode species location =
  Printf.sprintf
    {|{"species": "%s", "location": "%s", "tid": 15287, "sid": 51290,
       "frame_model": "switch"}|}
    species location
  |> Yojson.Safe.from_string |> Json_field.as_object "" |> get
  |> Wild_rng_plan.decode
  |> Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.detail)
  |> get

let monean () = decode "unown" "tanoby_ruins_monean_chamber"
let aimed l plan = Unown_hunt.aimed ~options:(options l) plan

let pokemon plan ~seed ~advance =
  let slots = get (Wild_rng_plan.slots plan) in
  R.Wild_encounter.pokemon_of_state
    (R.Rng_state.of_seed ~seed ~advance Method1)
    slots ~super_rod:false

(* What the Summary of the Pokémon at a state shows. *)
let summary (e : R.Wild_encounter.result) : R.Rng_miss_search.observation =
  let base = some (R.Base_stats.find (get (R.Base_stats.load ())) "unown") in
  let stats =
    R.Base_stats.compute_stats ~base:base.base ~nature:e.pokemon.nature
      ~ivs:e.pokemon.ivs ~level:e.level
  in
  {
    nature = Some e.pokemon.nature;
    gender = Genderless;
    level = e.level;
    stats = Some stats;
  }

let caught_seed = 0x7458
let caught_advance = 3009

(* The attempt's target, landed on [late] advances late. *)
let read_late plan ~late =
  let delays, seeds =
    get
      (Wild_rng_plan.seed_column_of ~seeds:plan.Wild_rng_plan.seeds
         ~seed_shift:0)
  in
  let row = some (List.find_index (( = ) caught_seed) (Array.to_list seeds)) in
  let target : Rng_miss_calibration.target =
    {
      seeds = plan.seeds;
      seed_shift = 0;
      seed = caught_seed;
      delay_ms = delays.(row);
      advance = caught_advance - late;
    }
  in
  pokemon plan ~seed:caught_seed ~advance:caught_advance
  |> summary
  |> Unown_catch.read plan target

let hit pid : R.Rng_miss_search.hit =
  {
    seed_index = 0;
    seed = 0;
    delay_ms = 0;
    advance = 0;
    pid = Int32.of_int pid;
    seed_delta_frames = 0;
    delay_delta_ms = 0;
    advance_delta = 0;
  }

let caught_a = 0x1BBAE850

(* Both halves flipped in the same bit: as shiny, another letter. *)
let shiny_other = caught_a lxor 0x00010001

(* Another letter, one half flipped above the bits a shiny leaves free. *)
let not_shiny = caught_a lxor 0x00110000
let tid_xor_sid = 15287 lxor 51290
let of_pids pids = Unown_catch.of_hits ~tid_xor_sid (List.map hit pids)
let reads r = equal_to ~printer:(Unown_catch.to_text ~plan:(monean ())) r

let option_tests =
  [
    ( "a letter's hunt targets a shiny of that letter" >:: fun _ ->
      let plan = get (aimed "?" (monean ())) in
      let target = get (Wild_rng_plan.target plan) in
      let e = pokemon plan ~seed:target.seed ~advance:target.advance in
      assert_that (L.to_string (L.of_pid e.pokemon.pid)) (text "?");
      assert_that (Capture_plan.target_name plan.capture.target) (text "unown")
    );
    ( "a letter the chamber does not have is refused" >:: fun _ ->
      assert_that
        (Result.map ignore (aimed "c" (monean ())))
        (is_error_and_holds
           (text
              "--options letter=c: tanoby_ruins_monean_chamber has no Unown C, \
               only A, ?")) );
    ( "Liptoo Chamber gives the C" >:: fun _ ->
      let plan = decode "unown" "tanoby_ruins_liptoo_chamber" in
      assert_that (get (aimed "c" plan)).species (text "unown-c") );
    ( "without the option, or for another species, the plan stays" >:: fun _ ->
      let plan = monean () and ekans = decode "ekans" "route_10" in
      assert_that
        (get (Unown_hunt.aimed ~options:Run_options.none plan)).species
        (text "unown");
      assert_that (get (aimed "c" ekans)).species (text "ekans") );
  ]

let catch_tests =
  [
    ( "the caught A reads as an A, on its target and 40 late" >:: fun _ ->
      let plan = monean () in
      assert_that (read_late plan ~late:0) (reads (Letter (letter "a")));
      assert_that (read_late plan ~late:40) (reads (Letter (letter "a"))) );
    ( "shiny candidates of two letters are not guessed between" >:: fun _ ->
      assert_that
        (of_pids [ caught_a; shiny_other ])
        (reads
           (Letters_disagree
              (List.sort compare [ L.of_pid caught_a; L.of_pid shiny_other ])))
    );
    ( "a candidate that is not shiny has no say" >:: fun _ ->
      assert_that
        (of_pids [ not_shiny; caught_a; caught_a ])
        (reads (Letter (letter "a")));
      assert_that (of_pids [ not_shiny ])
        (reads (Unknown "no shiny Unown near the target fits its summary")) );
    ( "the catch is named by its letter, only when it is sure" >:: fun _ ->
      let named pids = Unown_catch.species (of_pids pids) in
      assert_that (named [ caught_a ]) (text "unown-a");
      assert_that (named [ caught_a; shiny_other ]) (text "unown");
      assert_that (named []) (text "unown") );
    ( "a letter other than the one hunted is named" >:: fun _ ->
      let plan = get (aimed "?" (monean ())) in
      assert_that
        (Unown_catch.to_text ~plan (Letter (letter "a")))
        (text "the shiny Unown is the letter A, not the unown-? hunted") );
  ]

(* The caught A's texts and gender icon on the summary's first two pages. *)
let summary_probes (o : R.Rng_miss_search.observation) ~subscribed screen =
  let digits id n =
    let s = string_of_int n in
    let last = String.length s - 1 in
    List.init (last + 1) (fun k -> Printf.sprintf "%s.%d/%c" id k s.[last - k])
  in
  let stats = some o.stats in
  let on_page_2 =
    [ stats.atk; stats.def; stats.spa; stats.spd; stats.spe ]
    |> List.mapi (fun row n -> digits (Printf.sprintf "summary_stat.%d" row) n)
    |> List.concat
    |> List.append (digits "summary_hp" stats.hp)
  in
  let shown =
    match screen with
    | S.Summary_page { page = 1; _ } -> [ "summary_nature/HARDY nature." ]
    | S.Summary_page { page = 2; _ } -> on_page_2
    | _ -> []
  in
  let answer id =
    if String.starts_with ~prefix:"summary.gender." id then
      Some (id, Wire.Color_count { fraction = 0.; mean = None })
    else if
      List.exists
        (fun prefix -> String.starts_with ~prefix id)
        [ "summary_nature/"; "summary_hp."; "summary_stat." ]
    then
      let score = if List.mem id shown then 0. else 0.3 in
      Some (id, Wire.Template_match { score; x = 0.; y = 0. })
    else None
  in
  List.filter_map answer subscribed

(* [drop_right]: the game takes no RIGHT, so page 2 never shows. *)
let party_screen ~drop_right =
  let plan = monean () in
  let a = pokemon plan ~seed:caught_seed ~advance:caught_advance in
  let game = Party.react [ Party.member "UNOWN" a.level ] in
  let react screen (p : S.press) =
    if not (drop_right && p.buttons = [ Wire.Right ]) then game screen p
  in
  let screen = S.create ~react () in
  screen.more_probes <- summary_probes (summary a);
  screen

type caught = {
  star : string option;  (** the species the starred summary names *)
  letter_lines : string list;  (** the log lines on the letter *)
  overworld : bool;  (** the menus are closed *)
}

(* Slot 1's summary, a shiny, as the live hunt's steps read it. *)
let live_summary ~drop_right =
  let plan = monean () and logs = ref [] and star = ref None in
  let target =
    {
      (get (Wild_rng_plan.target plan)) with
      seed = caught_seed;
      advance = caught_advance;
    }
  in
  let steps =
    Wild_rng_steps.live_calibrated_game_steps ~open_stage:(Fun.const (Ok None))
      ~log:(fun line -> logs := line :: !logs)
      plan target
  in
  let screen = party_screen ~drop_right in
  ignore
    (S.run screen (fun () ->
         match steps.summary_at 1 with
         | Star species -> star := Some species
         | No_star _ -> ()));
  let on_letter = String.starts_with ~prefix:"Wild RNG: the shiny Unown" in
  {
    star = !star;
    letter_lines = List.filter on_letter (List.rev !logs);
    overworld = S.screen_at screen screen.clock_ms = S.Overworld;
  }

let kept_as species line c =
  assert_that c.star (is_some_and (text species));
  assert_that c.letter_lines (elements_are [ text line ]);
  assert_that c.overworld (equal_to ~printer:string_of_bool true)

let live_tests =
  [
    ( "the live steps log the letter of the shiny they caught" >:: fun _ ->
      live_summary ~drop_right:false
      |> kept_as "unown-a" "Wild RNG: the shiny Unown is the letter A." );
    ( "a summary page that never shows keeps the shiny, its letter not known"
    >:: fun _ ->
      live_summary ~drop_right:true
      |> kept_as "unown"
           "Wild RNG: the shiny Unown's letter is not known: its summary did \
            not read: summary page 2 did not show." );
  ]

let () =
  run_test_tt_main ("unown hunt" >::: option_tests @ catch_tests @ live_tests)
