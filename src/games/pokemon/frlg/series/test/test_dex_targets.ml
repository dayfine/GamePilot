(* Dex_targets: option parsing, evolution-line target counts and species
   filtering. *)

open Frlg_series

let dex_decl : Run_options.declared list =
  [
    {
      key = "target";
      value =
        One_of
          [
            "everything";
            "missing-on-dex";
            "version-exclusive";
            "version-exclusive-uncaught";
            "specific-list";
          ];
      presence = Default "everything";
      doc = "";
    };
    { key = "species"; value = Text; presence = Optional; doc = "" };
  ]

let opts pairs = Result.get_ok (Run_options.check dex_decl pairs)
let failures = ref 0
let ran = ref 0

let check ~show name expected actual =
  incr ran;
  if expected <> actual then (
    incr failures;
    Printf.eprintf "FAIL %s:\n  expected: %s\n  actual:   %s\n%!" name
      (show expected) (show actual))

let show_bool = string_of_bool
let show_int = string_of_int

let show_mode = function
  | None -> "None"
  | Some Dex_targets.Everything -> "Some Everything"
  | Some Missing_on_dex -> "Some Missing_on_dex"
  | Some Version_exclusive -> "Some Version_exclusive"
  | Some Version_exclusive_uncaught -> "Some Version_exclusive_uncaught"
  | Some (Specific_list xs) ->
      "Some (Specific_list [" ^ String.concat "; " xs ^ "])"

let show_result show_ok = function
  | Ok v -> "Ok (" ^ show_ok v ^ ")"
  | Error e -> "Error " ^ Printf.sprintf "%S" e

let test_options () =
  let check_opt name pairs expected =
    check ~show:(show_result show_mode) name expected
      (Dex_targets.of_options (opts pairs))
  in
  check ~show:(show_result show_mode) "no target declared -> None" (Ok None)
    (Dex_targets.of_options Run_options.none);
  check_opt "default target is everything" [] (Ok (Some Everything));
  check_opt "missing-on-dex"
    [ ("target", "missing-on-dex") ]
    (Ok (Some Missing_on_dex));
  check_opt "version-exclusive"
    [ ("target", "version-exclusive") ]
    (Ok (Some Version_exclusive));
  check_opt "specific-list parses species"
    [ ("target", "specific-list"); ("species", "Ekans, voltorb") ]
    (Ok (Some (Specific_list [ "ekans"; "voltorb" ])));
  check_opt "specific-list without species fails"
    [ ("target", "specific-list") ]
    (Error "--options target=specific-list requires --options species=SLUG,...");
  check_opt "species with everything fails"
    [ ("target", "everything"); ("species", "ekans") ]
    (Error
       "--options species=... is only used with --options target=specific-list")

let test_counts_and_filtering () =
  let wanted = [ ("ekans", 2); ("growlithe", 2); ("oddish", 2) ] in
  check ~show:show_int "required_count from the ledger" 2
    (Dex_targets.required_count ~wanted "oddish");
  check ~show:show_int "required_count of an unlisted species is 1" 1
    (Dex_targets.required_count ~wanted "voltorb");
  check ~show:show_int "remaining growlithe with 1 caught" 1
    (Dex_targets.remaining ~wanted ~counts:[ ("growlithe", 1) ] "growlithe");
  check ~show:show_int "remaining ekans with 2 caught" 0
    (Dex_targets.remaining ~wanted ~counts:[ ("ekans", 2) ] "ekans");
  check ~show:show_int "remaining with explicit target override" 2
    (Dex_targets.remaining ~wanted
       ~counts:[ ("voltorb", 1) ]
       ~target:3 "voltorb");
  let check_run name mode counts species expected =
    check ~show:show_bool name expected
      (Dex_targets.should_run ~wanted
         ~exclusives:{ own = [ "ekans" ]; other = [ "vulpix" ] }
         ~mode ~counts species)
  in
  check_run "non-catch checkpoint always runs" (Specific_list [ "ekans" ])
    [ ("ekans", 2) ]
    None true;
  check_run "everything skips species at target count" Everything
    [ ("voltorb", 1) ]
    (Some "voltorb") false;
  check_run "everything keeps species below evolution-line target" Everything
    [ ("ekans", 1) ]
    (Some "ekans") true;
  check_run "everything skips species once evolution-line target met" Everything
    [ ("ekans", 2) ]
    (Some "ekans") false;
  check_run "version-exclusive keeps ekans even when quota met"
    Version_exclusive
    [ ("ekans", 2) ]
    (Some "ekans") true;
  check_run "version-exclusive skips voltorb" Version_exclusive []
    (Some "voltorb") false;
  check_run "everything skips the other game's species" Everything []
    (Some "vulpix") false;
  check_run "a named species of the other game is skipped"
    (Specific_list [ "vulpix" ]) [] (Some "vulpix") false;
  check_run "version-exclusive-uncaught keeps ekans at 1/2"
    Version_exclusive_uncaught
    [ ("ekans", 1) ]
    (Some "ekans") true;
  check_run "version-exclusive-uncaught skips ekans at 2/2"
    Version_exclusive_uncaught
    [ ("ekans", 2) ]
    (Some "ekans") false;
  check_run "specific-list matches named species" (Specific_list [ "drowzee" ])
    [] (Some "drowzee") true;
  check_run "specific-list skips unnamed species" (Specific_list [ "drowzee" ])
    [] (Some "ekans") false

let plan_dir =
  Result.get_ok
    (Repo_io.Repo_files.require
       "src/games/pokemon/frlg/programs/dex_collection/plans")

let show_filter = function
  | Ok (kept, skipped) ->
      String.concat "," kept ^ " / " ^ String.concat "," skipped
  | Error e -> e

let test_copies () =
  let ids = [ "02-voltorb"; "14-voltorb"; "20-sell-rare-candies" ] in
  let filter mode counts =
    Result.map
      (fun (kept, skipped) -> (kept, List.map fst skipped))
      (Dex_targets.filter_checkpoints ~plan_dir
         ~wanted:[ ("voltorb", 3) ]
         ~exclusives:{ own = []; other = [] } ~mode ~counts ids)
  in
  check ~show:show_filter "the copies still needed, at the first catch"
    (Ok
       ([ "02-voltorb"; "02-voltorb"; "20-sell-rare-candies" ], [ "14-voltorb" ]))
    (filter Everything [ ("voltorb", 1) ]);
  check ~show:show_filter "a mode without the census: each once"
    (Ok (ids, []))
    (filter (Specific_list [ "voltorb" ]) [])

(* The save's game picks its version exclusives from the ledger's "only_in". *)
let test_exclusives () =
  let runs game species =
    let exclusives = Result.get_ok (Dex_needs.exclusives_of_both game) in
    Dex_targets.should_run ~wanted:[] ~exclusives ~mode:Version_exclusive
      ~counts:[] (Some species)
  in
  let check_game name game species expected =
    check ~show:show_bool name expected (runs game species)
  in
  check_game "a FireRed save's version exclusives have Elekid" Firered "elekid"
    true;
  check_game "a FireRed save's version exclusives have Scizor" Firered "scizor"
    true;
  check_game "a FireRed save's version exclusives lack Magby" Firered "magby"
    false;
  check_game "a LeafGreen save's version exclusives have Magby" Leafgreen
    "magby" true;
  check_game "a LeafGreen save's version exclusives have Slowking" Leafgreen
    "slowking" true;
  check_game "a LeafGreen save's version exclusives lack Elekid" Leafgreen
    "elekid" false;
  check_game "neither has Pikachu" Firered "pikachu" false

let leafgreen_only =
  [
    "26-0-pinsir-to-counter";
    "26-pinsir";
    "72-sandshrew";
    "73-vulpix";
    "74-bellsprout";
    "75-slowpoke";
    "76-staryu";
    "77-magmar";
    "94-sneasel";
    "95-marill";
    "96-remoraid";
    "99-misdreavus";
    "101-mantine";
  ]

let firered_only =
  [ "04-ekans"; "05-growlithe"; "10-0-scyther-to-counter"; "10-scyther" ]

(* The plan folder is one for both games: the save's game picks its plans. *)
let test_other_game () =
  let kept game mode =
    let exclusives = Result.get_ok (Dex_needs.exclusives_of_both game) in
    let ids = leafgreen_only @ firered_only @ [ "17-pikachu" ] in
    Result.map fst
      (Dex_targets.filter_checkpoints ~plan_dir ~wanted:[] ~exclusives ~mode
         ~counts:[] ids)
  in
  let show = show_result (String.concat ",") in
  check ~show "a FireRed run picks no LeafGreen plan"
    (Ok (firered_only @ [ "17-pikachu" ]))
    (kept Firered Everything);
  check ~show "a LeafGreen run picks no FireRed plan"
    (Ok (leafgreen_only @ [ "17-pikachu" ]))
    (kept Leafgreen Everything);
  (* Scyther's walk to the counter names no catch: it runs in every mode. *)
  check ~show "a FireRed run names a LeafGreen species in vain"
    (Ok [ "10-0-scyther-to-counter" ])
    (kept Firered (Specific_list [ "vulpix"; "magmar" ]));
  check ~show "a LeafGreen run's version exclusives" (Ok leafgreen_only)
    (kept Leafgreen Version_exclusive)

let () =
  test_options ();
  test_other_game ();
  test_exclusives ();
  test_counts_and_filtering ();
  test_copies ();
  if !failures = 0 then Printf.printf "dex_targets: %d ok\n%!" !ran
  else (
    Printf.eprintf "dex_targets: %d of %d failed\n%!" !failures !ran;
    exit 1)
