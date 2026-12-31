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

(* Scripted effect handler standing in for the daemon during
   Roamer_search.search: records each raced batch's first button/hold and
   returns the scripted outcome, so tests verify consecutive runs share no
   encounter state and walk_from_fly_spot interrupts do not fall into rounds. *)
let race_tag = function
  | Wire.Press { buttons = b :: _; hold_ms; _ } :: _ ->
      Printf.sprintf "%s:%d" (Wire.string_of_button b) hold_ms
  | _ -> "other"

let empty_frame : Wire.frame = { seq = 0; t_ms = 0.0; probes = [] }
let batch_done : Wire.batch_done = { batch_id = "0"; seq = 0; t_ms = 0.0 }

let run_scripted_search ?(on_read = fun () -> None)
    ~(on_race : string -> Effects.raced) ~(on_await : int -> Effects.awaited)
    ~roamer_route () =
  let reading = ref None in
  let config : Roamer_search.config =
    { fly_slot = 1; repels = []; roamer_route }
  in
  Effect.Deep.try_with
    (Roamer_search.search ~from_fly_spot:true ~log:ignore config ~reading)
    ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          match eff with
          | Effects.Subscribe probes ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k
                    (List.map (fun (p : Wire.probe_spec) -> p.id) probes))
          | Effects.Unsubscribe ids ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k ids)
          | Effects.Read ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k (on_read ()))
          | Effects.Submit _ ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k batch_done)
          | Effects.Await (_, timeout_ms) ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k (on_await timeout_ms))
          | Effects.Race (cmds, _) ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k (on_race (race_tag cmds)))
          | _ -> None);
    }

let bool = equal_to ~printer:string_of_bool

let run_to_gate () =
  let abort_cause =
    Pokemon_engine.Failure.cause "pokedex_stuck" "aborted in test"
  in
  let seen = ref [] in
  let found =
    run_scripted_search
      ~roamer_route:(Some (fun () -> Error abort_cause))
      ~on_race:(fun tag ->
        seen := tag :: !seen;
        match tag with
        | "Right:3000" | "Left:3000" -> Effects.Stopped empty_frame
        | _ -> Effects.Finished batch_done)
      ~on_await:(fun _ -> Effects.Holds empty_frame)
      ()
  in
  (found, List.rev !seen)

let search_state_tests =
  [
    ( "a search after an interrupted walk_from_fly_spot starts clean at the gate"
    >:: fun _ ->
      let fly_walk_stopped = ref false in
      let aborted = ref false in
      (try
         ignore
           (run_scripted_search ~roamer_route:None
              ~on_read:(fun () ->
                raise (Effects.Disconnected "stop after walk_from_fly_spot"))
              ~on_race:(fun tag ->
                if tag = "Right:25" then (
                  fly_walk_stopped := true;
                  Effects.Stopped empty_frame)
                else Effects.Finished batch_done)
              ~on_await:(fun _ ->
                raise (Effects.Disconnected "stop after walk_from_fly_spot"))
              ()
             : bool)
       with Effects.Disconnected _ -> aborted := true);
      assert_that !fly_walk_stopped (bool true);
      assert_that !aborted (bool true);
      let found, seen = run_to_gate () in
      assert_that found (bool false);
      assert_that seen
        (elements_are (List.map text [ "Right:25"; "Right:3000"; "Left:3000" ]))
    );
    ( "a search after an aborted walk_up encounter starts clean at the gate"
    >:: fun _ ->
      let walk_up_stopped = ref false in
      let aborted = ref false in
      (try
         ignore
           (run_scripted_search ~roamer_route:None
              ~on_race:(fun tag ->
                match tag with
                | "Right:3000" | "Left:3000" -> Effects.Stopped empty_frame
                | "Up:25" ->
                    walk_up_stopped := true;
                    Effects.Stopped empty_frame
                | _ -> Effects.Finished batch_done)
              ~on_await:(fun timeout_ms ->
                if timeout_ms = Wild_rng_steps.battle_timeout_ms then
                  raise (Effects.Disconnected "stop after walk_up encounter")
                else Effects.Holds empty_frame)
              ()
             : bool)
       with Effects.Disconnected _ -> aborted := true);
      assert_that !walk_up_stopped (bool true);
      assert_that !aborted (bool true);
      let found, seen = run_to_gate () in
      assert_that found (bool false);
      assert_that seen
        (elements_are (List.map text [ "Right:25"; "Right:3000"; "Left:3000" ]))
    );
    ( "a battle flash during walk_from_fly_spot does not misfire walk_down"
    >:: fun _ ->
      let seen = ref [] in
      let r =
        run_scripted_search ~roamer_route:None
          ~on_race:(fun tag ->
            seen := tag :: !seen;
            if tag = "Right:25" then Effects.Stopped empty_frame
            else Effects.Finished batch_done)
          ~on_await:(fun _ -> Effects.Timeout)
          ()
      in
      let ordered = List.rev !seen in
      assert_that r (bool false);
      assert_that (List.hd ordered) (text "Right:25");
      assert_that
        (List.exists (fun tag -> tag = "Down:25") ordered)
        (bool false);
      assert_that (List.exists (fun tag -> tag = "Up:25") ordered) (bool false);
      assert_that
        (List.exists (fun tag -> tag = "Right:3000") ordered)
        (bool false) );
  ]

let () =
  run_test_tt_main
    ("roaming_rng"
    >::: target_tests @ press_tests @ config_tests @ repel_tests @ hunt_tests
         @ search_state_tests)
