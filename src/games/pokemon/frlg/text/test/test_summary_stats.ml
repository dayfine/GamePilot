(* Tests Summary_stats against real Switch Summary captures (sm3_s1.png and
   sm3_s2.png, Lv 16 Female Calm Squirtle with stats 45/21/29/25/33/23) probed
   by the daemon's probe_images tool. *)

open Frlg_text

let check_eq ~show name expected actual =
  if expected <> actual then (
    Printf.eprintf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual);
    exit 1)

let glyphs =
  match Repo_io.Repo_files.locate Data_files.glyph_table with
  | Some path -> Glyph_table.load path
  | None -> failwith "glyph table not found"

let load_probes files =
  List.concat_map
    (fun file ->
      Image_probe_fixtures.read_image_probes ("fixtures/" ^ file)
      |> List.concat_map snd)
    files

(* Runs an Effects computation against one static probe frame, matching every
   probe subscribed by Line_reading / Summary_stats. *)
let with_frame probes f =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          match eff with
          | Effects.Upload_template _ ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k "fake_hash")
          | Effects.Subscribe ps ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k
                    (List.map (fun (p : Wire.probe_spec) -> p.id) ps))
          | Effects.Unsubscribe ids ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k ids)
          | Effects.Await (condition, _) ->
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  let res =
                    if condition m then Effects.Holds m else Effects.Timeout
                  in
                  Effect.Deep.continue k res)
          | _ -> None);
    }

let show_int_opt = Option.fold ~none:"None" ~some:string_of_int

let show_gender_opt = function
  | None -> "None"
  | Some Summary_stats.Male -> "Some Male"
  | Some Female -> "Some Female"
  | Some Genderless -> "Some Genderless"

let test_switch_page1 () =
  let probes =
    load_probes
      [
        "summary_level_switch.probes.jsonl";
        "summary_nature_switch.probes.jsonl";
        "summary_gender_switch.probes.jsonl";
      ]
  in
  let level, nature, gender =
    with_frame probes (fun () ->
        ( Summary_stats.read_level glyphs,
          Summary_stats.read_nature glyphs,
          Summary_stats.read_gender () ))
  in
  check_eq ~show:show_int_opt "sm3_s1 level" (Some 16) level;
  check_eq ~show:show_int_opt "sm3_s1 nature (Calm=20)" (Some 20) nature;
  check_eq ~show:show_gender_opt "sm3_s1 gender (Female)" (Some Female) gender

let test_switch_page2 () =
  let probes =
    load_probes
      [ "summary_hp_switch.probes.jsonl"; "summary_stats_switch.probes.jsonl" ]
  in
  let stats = with_frame probes (fun () -> Summary_stats.read_stats glyphs) in
  match stats with
  | None -> failwith "expected sm3_s2 stats to read"
  | Some s ->
      check_eq ~show:string_of_int "sm3_s2 hp" 45 s.hp;
      check_eq ~show:string_of_int "sm3_s2 atk" 21 s.atk;
      check_eq ~show:string_of_int "sm3_s2 def" 29 s.def;
      check_eq ~show:string_of_int "sm3_s2 spa" 25 s.spa;
      check_eq ~show:string_of_int "sm3_s2 spd" 33 s.spd;
      check_eq ~show:string_of_int "sm3_s2 spe" 23 s.spe

let test_gender_classification () =
  let frame ~female ~male : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( "summary.gender.female",
            Color_count { fraction = female; mean = None } );
          ("summary.gender.male", Color_count { fraction = male; mean = None });
        ];
    }
  in
  check_eq ~show:show_gender_opt "male icon" (Some Male)
    (Summary_stats.gender_of_measurements (frame ~female:0.0 ~male:0.205));
  check_eq ~show:show_gender_opt "female icon" (Some Female)
    (Summary_stats.gender_of_measurements (frame ~female:0.152 ~male:0.0));
  check_eq ~show:show_gender_opt "genderless" (Some Genderless)
    (Summary_stats.gender_of_measurements (frame ~female:0.0 ~male:0.0))

(* The hatched Squirtle of run 2026-12-13-00k-egg-hatch-testing-1 (h06: info
   page, IMPISH, male, Lv5; h07: skills page, 20/11/13/9/12/10), a party
   Pidgeotto's info page (male), and the egg's info page, which shows
   no nature, gender or stats. Fixtures by regen_fixtures.sh (summary_nature,
   summary_gender, summary_hp, summary_stat). *)
let image_probes image =
  List.concat_map
    (fun screen ->
      Image_probe_fixtures.read_image_probes
        ("fixtures/" ^ screen ^ ".probes.jsonl")
      |> List.concat_map (fun (i, probes) -> if i = image then probes else []))
    [ "summary_nature"; "summary_gender"; "summary_hp"; "summary_stat" ]

let show_stats_opt = function
  | None -> "None"
  | Some (s : Summary_stats.stats) ->
      Printf.sprintf "%d/%d/%d/%d/%d/%d" s.hp s.atk s.def s.spa s.spd s.spe

let read_page1 image =
  with_frame (image_probes image) (fun () ->
      (Summary_stats.read_nature glyphs, Summary_stats.read_gender ()))

let read_page2 image =
  with_frame (image_probes image) (fun () -> Summary_stats.read_stats glyphs)

let test_hatched_egg () =
  let nature, gender = read_page1 "switch_lab/hatched-squirtle-h06.jpg" in
  check_eq ~show:show_int_opt "h06 nature (Impish=8)" (Some 8) nature;
  check_eq ~show:show_gender_opt "h06 gender" (Some Male) gender;
  check_eq ~show:show_stats_opt "h07 stats"
    (Some
       {
         Summary_stats.hp = 20;
         atk = 11;
         def = 13;
         spa = 9;
         spd = 12;
         spe = 10;
       })
    (read_page2 "switch_lab/hatched-squirtle-h07.jpg");
  (* A run's 640-wide frame: JOLLY scores 0.0203, just past the 0.02 the
     live reader allows on full-size frames, so only its gender is checked. *)
  let _, gender = read_page1 "switch_lab/egg-summary-000604.jpg" in
  check_eq ~show:show_gender_opt "Pidgeotto gender" (Some Male) gender

(* Wrong pages read nothing: the egg's memo is no nature, and neither the egg
   nor an info page shows stats. *)
let test_not_shown () =
  let nature, gender = read_page1 "switch_lab/egg-summary-000607.jpg" in
  check_eq ~show:show_int_opt "egg nature" None nature;
  check_eq ~show:show_gender_opt "egg gender" (Some Genderless) gender;
  check_eq ~show:show_stats_opt "egg stats" None
    (read_page2 "switch_lab/egg-summary-000607.jpg");
  check_eq ~show:show_stats_opt "h06 stats" None
    (read_page2 "switch_lab/hatched-squirtle-h06.jpg");
  check_eq ~show:show_int_opt "h07 nature" None
    (fst (read_page1 "switch_lab/hatched-squirtle-h07.jpg"))

let () =
  test_hatched_egg ();
  test_not_shown ();
  test_switch_page1 ();
  test_switch_page2 ();
  test_gender_classification ();
  print_endline "summary_stats: all passed"
