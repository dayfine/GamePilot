(* The roaming legendary on the static_rng action: a roamer target picks the
   give_sapphire trigger, its target search generates the roamer's IVs, its
   blind presses are the fork's activate_roamer, and its search needs a Fly
   slot. *)

open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let command_text = function
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms
  | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
      Printf.sprintf "%s %d/%d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        hold_ms cooldown_ms

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let options pairs =
  Result.get_ok
    (Run_options.check
       [ Static_targets.roamer_target_declared; Static_targets.target_declared ]
       pairs)

let roamer_plan ?(pairs = []) () =
  Result.get_ok
    (Static_rng.decode ~options:(options pairs) ~fallback
       (obj
          {|{"species": "raikou", "species_option": "target",
             "frame_model": "switch", "advances": [3300, 8000]}|}))

let test_target () =
  let plan = roamer_plan () in
  check_eq ~show:string_of_bool "a roamer gives the Sapphire" true
    (plan.trigger = Give_sapphire);
  check_eq ~show:Fun.id "target option" "entei"
    (roamer_plan ~pairs:[ ("target", "entei") ] ()).species;
  let target = Result.get_ok (Static_rng.target plan) in
  check_eq ~show:string_of_int "the roamer's defense IV" 0
    target.pokemon.ivs.defense;
  check_eq ~show:string_of_bool "the in-game wait covers Celio's lines" true
    (target.timings.ingame_delay_ms >= 27000)

let test_presses () =
  let cmds =
    Static_encounter_presses.blind_presses ~trigger:Give_sapphire
      {
        seed_delay_ms = 50075;
        csf_delay_ms = 3333;
        recap_delay_ms = 1450;
        teachy_delay_ms = 0;
        ingame_delay_ms = 41333;
      }
    |> List.map command_text |> String.concat ", "
  in
  check_eq ~show:Fun.id "activate_roamer blind presses"
    "wait 50075, A 3000/0, wait 333, A 50/1450, B 50/2450, A 200/5300, A \
     200/1300, A 200/1300, A 200/1300, A 200/1300, A 200/3300, A 200/5300, A \
     200/1300, A 200/1300, A 200/1300, A 200/1300, A 200/14633, A 200/800"
    cmds

let test_config () =
  let args = obj {|{"repel": "max-repel"}|} in
  (match Roamer_search.config ~options:Run_options.none args with
  | Ok _ -> failwith "expected a missing fly_slot to fail"
  | Error c ->
      check_eq ~show:Fun.id "no fly slot" "fly_slot_unset"
        (List.hd
           (String.split_on_char ':' (Pokemon_engine.Failure.cause_to_string c))));
  let fly =
    Result.get_ok
      (Run_options.check
         [
           {
             key = "fly_slot";
             value = Int_range (1, 6);
             presence = Optional;
             doc = "the Fly user";
           };
         ]
         [ ("fly_slot", "3") ])
  in
  let c = Result.get_ok (Roamer_search.config ~options:fly args) in
  check_eq ~show:string_of_int "fly slot" 3 c.fly_slot;
  check_eq ~show:Fun.id "repel" "max-repel" c.repel

let () =
  test_target ();
  test_presses ();
  test_config ();
  print_endline "roaming_rng: all passed"
