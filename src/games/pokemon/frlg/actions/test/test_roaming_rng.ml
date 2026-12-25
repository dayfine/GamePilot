(* The roaming legendary on the static_rng action: a roamer target picks the
   give_sapphire trigger, its target search generates the roamer's IVs, its
   blind presses are Celio's lines with the last A timed, and its search needs
   a Fly slot and takes any Repel, the plan's first. *)

open OUnit2
open Matchers
open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let command_text = function
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let fly_slot_declared : Run_options.declared =
  {
    key = "fly_slot";
    value = Int_range (1, 6);
    presence = Optional;
    doc = "the Fly user";
  }

let options pairs =
  Result.get_ok
    (Run_options.check
       [ Static_targets.roamer_target_declared; fly_slot_declared ]
       pairs)

let roamer_plan ?(pairs = []) () =
  Static_rng.decode ~options:(options pairs) ~fallback
    (obj
       {|{"species": "raikou", "species_option": "target",
          "frame_model": "switch", "advances": [3300, 8000]}|})

let int = equal_to ~printer:string_of_int

let with_plan f =
  match roamer_plan () with
  | Ok plan -> f plan
  | Error c -> assert_failure (Pokemon_engine.Failure.cause_to_string c)

let with_target f =
  with_plan (fun plan ->
      match Static_rng.target plan with
      | Ok target -> f target
      | Error e -> assert_failure e)

let target_tests =
  [
    ( "a roamer gives the Sapphire" >:: fun _ ->
      with_plan (fun plan ->
          assert_that
            (Static_rng.press_sequence plan.trigger)
            (equal_to Frlg_rng.Press_sequence.Roamer)) );
    ( "the target option picks the roamer" >:: fun _ ->
      assert_that
        (Result.map
           (fun (p : Static_rng.plan) -> p.species)
           (roamer_plan ~pairs:[ ("target", "entei") ] ()))
        (is_ok_and_holds (equal_to "entei")) );
    ( "the roamer's target has a roamer's IVs" >:: fun _ ->
      with_target (fun target -> assert_that target.pokemon.ivs.defense (int 0))
    );
    ( "the in-game wait covers Celio's lines" >:: fun _ ->
      with_target (fun target ->
          assert_that target.timings.ingame_delay_ms (ge (module Int_ord) 27000))
    );
  ]

let presses =
  Static_encounter_presses.blind_presses ~trigger:Give_sapphire
    {
      seed_delay_ms = 50075;
      csf_delay_ms = 3333;
      recap_delay_ms = 1450;
      teachy_delay_ms = 0;
      ingame_delay_ms = 41333;
    }
  |> List.map command_text

(* After the five title and continue presses: Celio's lines. *)
let celio = List.filteri (fun i _ -> i >= 5) presses
let text = equal_to ~printer:Fun.id

let press_tests =
  [
    ( "the title presses come first" >:: fun _ ->
      assert_that (List.hd presses) (text "wait 50075") );
    ( "thirteen A presses after the title" >:: fun _ ->
      assert_that celio (size_is 13) );
    ( "the Sapphire's line waits 5300 ms" >:: fun _ ->
      assert_that (List.hd celio) (text "A 200/5300") );
    ( "the timed A waits the in-game delay less Celio's lines" >:: fun _ ->
      assert_that (List.nth celio 11) (text "A 200/14633") );
    ( "the release A waits 800 ms" >:: fun _ ->
      assert_that (List.nth celio 12) (text "A 200/800") );
  ]

let no_fly : Fly_args.game_steps = { read_party_moves = (fun () -> Ok []) }

let config_tests =
  [
    ( "no fly slot fails" >:: fun _ ->
      assert_that
        (Result.map_error Pokemon_engine.Failure.cause_to_string
           (Roamer_search.config ~fly:no_fly ~options:Run_options.none
              (obj "{}")))
        (is_error_and_holds (contains_substring "fly_slot_unset")) );
    ( "the fly slot comes from the run's option" >:: fun _ ->
      assert_that
        (Result.map
           (fun (c : Roamer_search.config) -> c.fly_slot)
           (Roamer_search.config ~fly:no_fly
              ~options:(options [ ("fly_slot", "3") ])
              (obj "{}")))
        (is_ok_and_holds (int 3)) );
    ( "the plan's repel is tried first" >:: fun _ ->
      assert_that
        (Result.map
           (fun (c : Roamer_search.config) -> c.repels)
           (Roamer_search.config ~fly:no_fly
              ~options:(options [ ("fly_slot", "3") ])
              (obj {|{"repel": "repel"}|})))
        (is_ok_and_holds
           (elements_are
              (List.map equal_to [ "repel"; "max-repel"; "super-repel" ]))) );
    ( "a repel that is no string fails" >:: fun _ ->
      assert_that
        (Result.map_error Pokemon_engine.Failure.cause_to_string
           (Roamer_search.config ~fly:no_fly
              ~options:(options [ ("fly_slot", "3") ])
              (obj {|{"repel": 3}|})))
        (is_error_and_holds (contains_substring "bad_args")) );
  ]

let repel_tests =
  [
    ( "no repel named: the fallbacks in order" >:: fun _ ->
      assert_that
        (Roamer_repel.choices None)
        (elements_are
           (List.map equal_to [ "max-repel"; "super-repel"; "repel" ])) );
    ( "a named fallback moves to the front" >:: fun _ ->
      assert_that
        (Roamer_repel.choices (Some "super-repel"))
        (elements_are
           (List.map equal_to [ "super-repel"; "max-repel"; "repel" ])) );
    ( "a roamer target roams" >:: fun _ ->
      assert_that
        (Roamer_repel.roams ~options:(options [])
           (obj {|{"species": "raikou", "species_option": "target"}|}))
        (equal_to true) );
    ( "a static target does not roam" >:: fun _ ->
      assert_that
        (Roamer_repel.roams ~options:(options [])
           (obj {|{"species": "snorlax", "trigger": "poke_flute"}|}))
        (equal_to false) );
  ]

(* The hunt: each find's intro read in turn (an unread one resets without a
   calibration catch), the battle left only after a shiny. *)
type hunt = { finds : int ref; leaves : int ref }

let hunt_steps verdicts =
  let h = { finds = ref 0; leaves = ref 0 } in
  let verdict () =
    Option.value ~default:Frlg_readers.Shiny_encounter_reader.Unknown
      (List.nth_opt verdicts (!(h.finds) - 1))
  in
  let pc : Wild_rng.policy_catch_steps =
    {
      find_encounter =
        (fun () ->
          incr h.finds;
          true);
      detect_shiny =
        Some
          (fun () ->
            {
              verdict = verdict ();
              wild_intro_ms = None;
              phase = Intro_complete;
            });
      on_miss = (fun ~party:_ -> failwith "an unread intro was calibrated");
      leave_shiny = Fun.const None;
      catch_battle = (fun ~shiny:_ -> failwith "the hunt threw a ball");
      finish_catch = (fun _ -> failwith "the hunt finished a catch");
      hand_over = (fun _ -> failwith "the hunt handed over");
    }
  in
  let steps : Wild_rng.game_steps =
    {
      catch = (fun _ ~party:_ -> failwith "the hunt started a catch");
      policy_catch = Some pc;
      keep_plain = false;
      summary_at = (fun _ -> failwith "the hunt opened a summary");
      log = ignore;
      show_counters = ignore;
    }
  in
  (h, steps)

let hunt verdicts ~attempts =
  let h, steps = hunt_steps verdicts in
  let r =
    Roamer_hunt.run steps ~leave:(fun () -> incr h.leaves) ~attempts ~party:3
  in
  (h, r)

let hunt_tests =
  [
    ( "a shiny intro is left" >:: fun _ ->
      let h, _ = hunt [ Unknown; Shiny ] ~attempts:3 in
      assert_that !(h.leaves) (int 1) );
    ( "a shiny intro passes" >:: fun _ ->
      let _, r = hunt [ Unknown; Shiny ] ~attempts:3 in
      assert_that (Result.is_ok r) (equal_to true) );
    ( "the battle is left after the shiny's find" >:: fun _ ->
      let h, _ = hunt [ Unknown; Shiny ] ~attempts:3 in
      assert_that !(h.finds) (int 2) );
    ( "no shiny: no battle left" >:: fun _ ->
      let h, _ = hunt [ Unknown; Unknown ] ~attempts:2 in
      assert_that !(h.leaves) (int 0) );
    ( "no shiny fails" >:: fun _ ->
      let _, r = hunt [ Unknown; Unknown ] ~attempts:2 in
      assert_that (Result.is_error r) (equal_to true) );
  ]

let () =
  run_test_tt_main
    ("roaming_rng"
    >::: target_tests @ press_tests @ config_tests @ repel_tests @ hunt_tests)
