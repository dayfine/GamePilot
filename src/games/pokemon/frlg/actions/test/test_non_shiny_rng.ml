(* Non-shiny wild_rng and gift_rng (--options shiny=false): decoding without
   tid/sid/seeds and running Capture on fake game steps. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let options_of pairs =
  let decl : Run_options.declared list =
    [
      {
        key = "shiny";
        value = One_of [ "true"; "false" ];
        presence = Default "true";
        doc = "";
      };
      {
        key = "ball";
        value =
          One_of [ "poke-ball"; "great-ball"; "ultra-ball"; "luxury-ball" ];
        presence = Optional;
        doc = "";
      };
      {
        key = "balls";
        value = Int_range (1, 999);
        presence = Optional;
        doc = "";
      };
    ]
  in
  Result.get_ok (Run_options.check decl pairs)

let decode_wild ?options json () =
  match Non_shiny_rng.decode_wild ?options (obj json) with
  | Ok (method_, plan) ->
      Printf.sprintf "%s: %s"
        (Wild_rng_plan.encounter_method_to_string method_)
        (Capture_plan.describe plan)
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let decode_gift ?options json () =
  match Gift_rng.decode_non_shiny ?options (obj json) with
  | Ok (species, dialog, row) ->
      Printf.sprintf "%s %s row=%d" species (Gift_dialog.to_string dialog) row
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let run_non_shiny_capture () =
  let options =
    options_of [ ("shiny", "false"); ("ball", "great-ball"); ("balls", "10") ]
  in
  let _, plan =
    Result.get_ok
      (Non_shiny_rng.decode_wild ~options (obj {|{"species": "growlithe"}|}))
  in
  let encounters =
    ref
      [
        { Capture.species = Some "pidgey"; caught = true };
        { Capture.species = Some "growlithe"; caught = false };
      ]
  in
  let fled = ref 0 and throws = ref 0 and finished = ref [] in
  let fake_game_steps : Capture.game_steps =
    {
      find_encounter = (fun () -> !encounters <> []);
      read_encounter =
        (fun () ->
          match !encounters with
          | e :: rest ->
              encounters := rest;
              e
          | [] -> { species = None; caught = false });
      flee =
        (fun () ->
          incr fled;
          true);
      throw_ball =
        (fun () ->
          incr throws;
          Capture.Caught);
      finish_catch =
        (fun dest ->
          finished := dest :: !finished;
          true);
      log = ignore;
    }
  in
  let result = Capture.run fake_game_steps plan ~party:5 in
  let party =
    Capture.party_after
      (Party_roster.of_list [ "a"; "b"; "c"; "d"; "e" ])
      result
  in
  Printf.sprintf "%s enc=%d fled=%d throws=%d party=%d"
    (Capture.end_name result.end_)
    result.encounters !fled !throws (Party_roster.size party)

(* The Safari Zone with no RNG: the zone is entered (gate dialog and walk)
   before any battle is looked for; another species is fled, the plan's caught
   with the Safari turns. *)
let run_safari ~catches () =
  let calls = ref [] in
  let note s = calls := s :: !calls in
  let foes = ref [ Some "rhyhorn"; Some "kangaskhan" ] in
  let catches = ref catches in
  let fake_game_steps : Safari_wild_catch.game_steps =
    {
      enter_zone = (fun () -> note "enter");
      find_encounter =
        (fun () ->
          note "find";
          !foes <> []);
      read_species =
        (fun () ->
          match !foes with
          | f :: rest ->
              foes := rest;
              f
          | [] -> None);
      flee =
        (fun () ->
          note "flee";
          true);
      catch =
        (fun () ->
          note "turns";
          match !catches with
          | c :: rest ->
              catches := rest;
              c
          | [] -> Safari_wild_catch.Got_away);
      finish_catch =
        (fun () ->
          note "finish";
          true);
      log = ignore;
    }
  in
  let r =
    Safari_wild_catch.run fake_game_steps ~species:"kangaskhan"
      ~max_encounters:100
  in
  Printf.sprintf "%s enc=%d: %s"
    (Safari_wild_catch.end_name r.end_)
    r.encounters
    (String.concat " " (List.rev !calls))

let () =
  Table_test.run "non_shiny_rng"
    [
      case "is_shiny: unset defaults to true"
        (fun () -> string_of_bool (Non_shiny_rng.is_shiny Run_options.none))
        "true";
      case "is_shiny: shiny=true"
        (fun () ->
          string_of_bool
            (Non_shiny_rng.is_shiny (options_of [ ("shiny", "true") ])))
        "true";
      case "is_shiny: shiny=false"
        (fun () ->
          string_of_bool
            (Non_shiny_rng.is_shiny (options_of [ ("shiny", "false") ])))
        "false";
      case "wild_rng shiny=false decodes without tid/sid/seeds"
        (decode_wild {|{"species": "growlithe", "location": "route_7"}|})
        "grass: 1 growlithe, 100 encounters, 20 ultra-ball";
      case "wild_rng shiny=false applies --options ball and balls"
        (decode_wild
           ~options:
             (options_of
                [ ("shiny", "false"); ("ball", "luxury-ball"); ("balls", "30") ])
           {|{"species": "ekans"}|})
        "grass: 1 ekans, 100 encounters, 30 luxury-ball";
      case "wild_rng shiny=false accepts super_rod and good_rod"
        (decode_wild {|{"species": "shellder", "method": "super_rod"}|})
        "super_rod: 1 shellder, 100 encounters, 20 ultra-ball";
      case "wild_rng shiny=false keeps good_rod distinct from super_rod"
        (decode_wild {|{"species": "krabby", "method": "good_rod"}|})
        "good_rod: 1 krabby, 100 encounters, 20 ultra-ball";
      case "wild_rng shiny=false accepts surf"
        (decode_wild {|{"species": "psyduck", "method": "surf"}|})
        "surf: 1 psyduck, 100 encounters, 20 ultra-ball";
      case "wild_rng shiny=false at a Safari Zone location is its area"
        (decode_wild
           {|{"species": "kangaskhan", "location": "safari_zone_area_1_east",
              "ball": "safari-ball", "balls": 30}|})
        "safari_east: 1 kangaskhan, 100 encounters, 30 safari-ball";
      case "Safari, no RNG: enter the zone, flee a Rhyhorn, catch Kangaskhan"
        (run_safari ~catches:[ Safari_wild_catch.Caught ])
        "all_caught enc=2: enter find flee find turns finish";
      case "Safari, no RNG: the target got away, then no battle starts"
        (run_safari ~catches:[ Safari_wild_catch.Got_away ])
        "no_encounter enc=2: enter find flee find turns find";
      case "wild_rng shiny=false refuses unknown method"
        (decode_wild {|{"species": "psyduck", "method": "headbutt"}|})
        "bad_args: wild_rng: method is headbutt, not grass, surf, good_rod, or \
         super_rod";
      case "wild_rng shiny=false refuses empty species"
        (decode_wild {|{"species": ""}|})
        "bad_args: wild_rng: species is empty";
      case "gift_rng shiny=false decodes prize without tid/sid/seeds"
        (decode_gift {|{"species": "scyther", "prize_row": "3"}|})
        "scyther prize_counter row=3";
      case "wild_rng shiny=false runs Capture: flees non-target, catches target"
        run_non_shiny_capture "caught enc=2 fled=1 throws=1 party=6";
    ]
