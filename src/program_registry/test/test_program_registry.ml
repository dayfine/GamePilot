(* The registry's entries against the repo: unique ids, docs and checkpoint
   folders that exist, plans that decode; and the lookups the CLI and the
   backfill use. *)

module R = Program_registry

let case name input expectation = { Table_test.name; input; expectation }
let ids () = List.map (fun (p : R.t) -> p.id) R.all

let duplicates () =
  let sorted = List.sort compare (ids ()) in
  let rec go = function
    | a :: (b :: _ as rest) -> if a = b then a :: go rest else go rest
    | _ -> []
  in
  String.concat ", " (go sorted)

(* Each program's repo paths that do not exist. *)
let missing field () =
  List.filter_map
    (fun (p : R.t) ->
      match field p with
      | Some path when Repo_io.Repo_files.locate path = None ->
          Some (p.id ^ ": " ^ path)
      | _ -> None)
    R.all
  |> String.concat ", "

let plans_in dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun n -> Filename.check_suffix n ".plan.json")
  |> List.map (Filename.concat dir)

(* PLZA's plans are over its own rules: they decode with Plza_engine. *)
let plza_plan_error file =
  match Plza_engine.Plan_decode.load file with
  | Ok _ -> None
  | Error e -> Some (file ^ ": " ^ e)

let frlg_plan_error file =
  match Frlg_checkpoints.Plan_file.load file with
  | Error e -> Some (file ^ ": " ^ e)
  | Ok plan -> (
      match Frlg_checkpoints.Checkpoint_run.check_plan plan with
      | Ok () -> None
      | Error e -> Some (file ^ ": " ^ e))

(* BDSP's plans are over its own rules: they decode with Bdsp_engine. *)
let bdsp_plan_error file =
  match Bdsp_engine.Plan_decode.load file with
  | Ok _ -> None
  | Error e -> Some (file ^ ": " ^ e)

(* Every plan of every program's folder that does not decode or check. *)
let bad_plans () =
  List.concat_map
    (fun (p : R.t) ->
      match Option.bind p.checkpoints Repo_io.Repo_files.locate with
      | None -> []
      | Some dir ->
          let plan_error =
            match p.rules with
            | Plza_story | Pokemon_home | Plza_gifts -> plza_plan_error
            | Switch_delete_save | Octopath0 -> (
                fun file ->
                  match Repo_io.Json_file.read file with
                  | Ok _ -> None
                  | Error e -> Some (file ^ ": " ^ e))
            | Bdsp_underground | Bdsp_static_rng | Bdsp_battle_catch ->
                bdsp_plan_error
            | Sv_story | Pokemon_home_dex_sync_sv | Pokemon_home_team_check_sv
            | Sv_dex_rewards -> (
                fun file ->
                  match Sv_engine.Plan_decode.load file with
                  | Ok _ -> None
                  | Error e -> Some (file ^ ": " ^ e))
            | Swsh_story -> (
                fun file ->
                  match Swsh_engine.Plan_decode.load file with
                  | Ok _ -> None
                  | Error e -> Some (file ^ ": " ^ e))
            | Pokemon_grid -> frlg_plan_error
            | Bdsp_story -> (
                fun file ->
                  match Pokemon_engine.Plan_decode.load file with
                  | Ok _ -> None
                  | Error e -> Some (file ^ ": " ^ e))
          in
          List.filter_map plan_error (plans_in dir))
    R.all
  |> String.concat "\n"

let plan_count () =
  match
    Repo_io.Repo_files.locate
      "src/games/pokemon/frlg/programs/glitch/mail_glitch/plans"
  with
  | Some dir -> string_of_bool (plans_in dir <> [])
  | None -> "no folder"

(* A run's --viewport for [program] given [flag], as the CLI prints it. *)
let viewport_for program flag =
  match R.check_viewport (Option.bind program R.find) flag with
  | Ok (Some v) -> v
  | Ok None -> "default"
  | Error e -> "error: " ^ e

(* Every game's delete-save icons that are not found from here. *)
let missing_icons () =
  List.concat_map (fun (g : R.game) -> g.delete_save_icons) R.games
  |> List.filter_map (fun (key, path) ->
         if Repo_io.Repo_files.locate path = None then Some (key ^ ": " ^ path)
         else None)
  |> String.concat ", "

(* The lab game an id (or none) picks, or its error. *)
let lab_game_text id =
  match R.lab_game id with
  | Ok (g, home) -> g.game_id ^ " " ^ home.title ^ " " ^ home.lab_panel
  | Error e -> "error: " ^ e

(* The lab game named with $GAMEPILOT_LAB_GAME set to [value]. *)
let lab_game_named_text value =
  Unix.putenv "GAMEPILOT_LAB_GAME" value;
  Option.value (R.lab_game_named ()) ~default:"none"

(* Every program whose options declaration has an error of its own. *)
let bad_options () =
  List.filter_map
    (fun (p : R.t) ->
      match Run_options.check_declaration p.options with
      | Ok () -> None
      | Error e -> Some (p.id ^ ": " ^ e))
    R.all
  |> String.concat ", "

(* A run's --options for [program], as gamepilot run reads them. *)
let options_for program given =
  match R.check_options (Option.bind program R.find) given with
  | Ok t -> "ok " ^ Run_options.to_text t
  | Error e -> "error: " ^ e

let id_of = function Some (p : R.t) -> p.id | None -> "none"

(* frlg.ace's item choices against the vetted table's items
   (src/games/pokemon/frlg/assets/ace_presets.json): a preset added to one and not the
   other shows here. *)
let ace_items () =
  let declared =
    match R.find "frlg.ace" with
    | None -> "no frlg.ace"
    | Some p -> (
        match
          List.find_opt
            (fun (d : Run_options.declared) -> d.key = "item")
            p.options
        with
        | Some { value = One_of items; _ } -> String.concat ", " items
        | _ -> "no item choice")
  in
  match Frlg_actions.Ace_presets.load () with
  | Error e -> e
  | Ok t ->
      let table = String.concat ", " (Frlg_actions.Ace_presets.slugs t) in
      if declared = table then "same" else declared ^ " | " ^ table

let () =
  Table_test.run "program_registry"
    [
      case "ids are unique" duplicates "";
      case "every doc exists" (missing (fun p -> Some p.doc)) "";
      case "every doc is under docs/guide/<game>/<short_id>.md"
        (fun () ->
          List.filter_map
            (fun (p : R.t) ->
              let expected =
                "docs/guide/" ^ p.game.game_id ^ "/" ^ R.short_id p ^ ".md"
              in
              if p.doc = expected then None
              else Some (p.id ^ ": " ^ p.doc ^ " <> " ^ expected))
            R.all
          |> String.concat ", ")
        "";
      case "every checkpoints folder exists"
        (missing (fun p -> p.checkpoints))
        "";
      case "every delete-save icon exists" missing_icons "";
      case "lab game: none given, the one with Switch HOME data"
        (fun () -> lab_game_text None)
        "frlg FireRed PokemonFRLG:AutoStory";
      case "lab game: by id"
        (fun () -> lab_game_text (Some "frlg"))
        "frlg FireRed PokemonFRLG:AutoStory";
      case "lab game: a game with no Switch HOME data"
        (fun () -> lab_game_text (Some "plza"))
        "error: plza has no Switch HOME data; games with it: frlg";
      case "lab game: an unknown id"
        (fun () -> lab_game_text (Some "unknown"))
        "error: no game unknown; games with Switch HOME data: frlg";
      case "lab game named: empty is none"
        (fun () -> lab_game_named_text "")
        "none";
      case "lab game named: an id" (fun () -> lab_game_named_text "swsh") "swsh";
      case "the mail glitch folder has plans" plan_count "true";
      case "every plan decodes and checks" bad_plans "";
      case "find by id"
        (fun () -> id_of (R.find "frlg.mail_glitch"))
        "frlg.mail_glitch";
      case "find by the part after the game"
        (fun () -> id_of (R.find "mail_glitch"))
        "frlg.mail_glitch";
      case "SV AutoStory picks SV rules"
        (fun () ->
          match R.find "sv.autostory" with
          | Some { rules = Sv_story; _ } -> "sv"
          | _ -> "missing")
        "sv";
      case "AutoStory needs the game id"
        (fun () -> id_of (R.find "autostory"))
        "none";
      case "find: unknown" (fun () -> id_of (R.find "mail")) "none";
      case "plan dir: relative, trailing slash"
        (fun () ->
          id_of
            (R.of_plan_dir
               "src/games/pokemon/frlg/programs/glitch/mail_glitch/plans/"))
        "frlg.mail_glitch";
      case "plan dir: absolute, ./ inside"
        (fun () ->
          id_of
            (R.of_plan_dir
               "/x/GamePilot/./src/games/pokemon/frlg/programs/glitch/mail_glitch/plans"))
        "frlg.mail_glitch";
      case "plan dir: Windows backslash separators"
        (fun () ->
          id_of
            (R.of_plan_dir
               {|C:\GamePilot\src\games\pokemon\frlg\programs\glitch\mail_glitch\plans\|}))
        "frlg.mail_glitch";
      case "plan dir: a scratch copy is no program"
        (fun () -> id_of (R.of_plan_dir "/tmp/mail_glitch/plans"))
        "none";
      case "checkpoint: 07-glitch-prep is the mail glitch's"
        (fun () -> id_of (R.of_checkpoint "07-glitch-prep"))
        "frlg.mail_glitch";
      case "checkpoint: a scratch plan's id is no program's"
        (fun () -> id_of (R.of_checkpoint "pc-01"))
        "none";
      case "every FRLG program shows the GBA app's picture"
        (fun () ->
          List.filter
            (fun (p : R.t) ->
              p.game.game_id = "frlg" && p.viewport <> R.Nso_gba)
            R.all
          |> List.map (fun (p : R.t) -> p.id)
          |> String.concat ", ")
        "";
      case "viewport: the program's, no flag"
        (fun () -> viewport_for (Some "frlg.mail_glitch") None)
        "nso-gba";
      case "viewport: a flag that agrees"
        (fun () -> viewport_for (Some "frlg.mail_glitch") (Some "nso-gba"))
        "nso-gba";
      case "viewport: a flag that disagrees is an error"
        (fun () -> viewport_for (Some "frlg.mail_glitch") (Some "native"))
        "error: --viewport native: frlg.mail_glitch's game picture is nso-gba \
         (program_registry); drop --viewport, or fix the program's descriptor";
      case "viewport: no program, the flag as given"
        (fun () -> viewport_for None (Some "0.1,0,0.8,1"))
        "0.1,0,0.8,1";
      case "viewport: no program, no flag"
        (fun () -> viewport_for None None)
        "default";
      case "every options declaration is sound" bad_options "";
      case "frlg.ace's items are the preset table's" ace_items "same";
      case "options: none given to a program that takes none"
        (fun () -> options_for (Some "pokemon_home.bank-plza") [])
        "ok ";
      case "options: refused by a program that takes none"
        (fun () ->
          options_for (Some "pokemon_home.bank-plza") [ ("item", "x") ])
        "error: --options item: this program takes no options";
      case "options: frlg.sevii_story defaults to blastoise"
        (fun () -> options_for (Some "frlg.sevii_story") [])
        "ok game=firered sweeper=blastoise";
      case "options: frlg.sevii_story accepts another sweeper"
        (fun () ->
          options_for (Some "frlg.sevii_story") [ ("sweeper", "charizard") ])
        "ok game=firered sweeper=charizard";
      case "options: frlg.autostory defaults to squirtle with mail glitch"
        (fun () -> options_for (Some "frlg.autostory") [])
        "ok starter=squirtle use_mail_glitch=true game=firered gender=boy \
         fossil=helix pre_brock_catches=0 sid_finder=false starter_rng=false \
         snorlax_rng=false target_advances=3001 candidates=5";
      case "options: frlg.autostory accepts charmander"
        (fun () ->
          options_for (Some "frlg.autostory") [ ("starter", "charmander") ])
        "ok starter=charmander use_mail_glitch=true game=firered gender=boy \
         fossil=helix pre_brock_catches=0 sid_finder=false starter_rng=false \
         snorlax_rng=false target_advances=3001 candidates=5";
      case "options: frlg.autostory accepts use_mail_glitch=false"
        (fun () ->
          options_for (Some "frlg.autostory") [ ("use_mail_glitch", "false") ])
        "ok starter=squirtle use_mail_glitch=false game=firered gender=boy \
         fossil=helix pre_brock_catches=0 sid_finder=false starter_rng=false \
         snorlax_rng=false target_advances=3001 candidates=5";
      case "options: frlg.autostory accepts gender=girl and pre_brock_catches=2"
        (fun () ->
          options_for (Some "frlg.autostory")
            [ ("gender", "girl"); ("pre_brock_catches", "2") ])
        "ok starter=squirtle use_mail_glitch=true game=firered gender=girl \
         fossil=helix pre_brock_catches=2 sid_finder=false starter_rng=false \
         snorlax_rng=false target_advances=3001 candidates=5";
      case "options: frlg.autostory refuses invalid starter"
        (fun () ->
          options_for (Some "frlg.autostory") [ ("starter", "pikachu") ])
        "error: --options starter=pikachu: starter is bulbasaur | charmander | \
         squirtle";
      case "options: frlg.mail_glitch defaults to blastoise and blizzard"
        (fun () -> options_for (Some "frlg.mail_glitch") [])
        "ok game=firered sweeper=blastoise depleted-move=blizzard";
      case "options: frlg.mail_glitch overrides sweeper and depleted-move"
        (fun () ->
          options_for (Some "frlg.mail_glitch")
            [ ("sweeper", "charizard"); ("depleted-move", "fire-blast") ])
        "ok game=firered sweeper=charizard depleted-move=fire-blast";
      case "options: frlg.mail_glitch on LeafGreen with Venusaur"
        (fun () ->
          options_for (Some "frlg.mail_glitch")
            [
              ("game", "leafgreen");
              ("sweeper", "venusaur");
              ("ball", "great-ball");
            ])
        "ok game=leafgreen sweeper=venusaur ball=great-ball \
         depleted-move=blizzard";
      case "options: frlg.ace plays FireRed when no game is named"
        (fun () ->
          options_for (Some "frlg.ace")
            [ ("item", "luxury-ball"); ("withdraw", "300") ])
        "ok game=firered item=luxury-ball withdraw=300";
      case "options: frlg.ace on LeafGreen"
        (fun () ->
          options_for (Some "frlg.ace")
            [
              ("game", "leafgreen"); ("item", "luxury-ball"); ("withdraw", "1");
            ])
        "ok game=leafgreen item=luxury-ball withdraw=1";
      case "options: frlg.ace_setup on LeafGreen"
        (fun () ->
          options_for (Some "frlg.ace_setup")
            [ ("game", "leafgreen"); ("fly_slot", "4") ])
        "ok game=leafgreen fly_slot=4";
      case "options: frlg.dex_collection accepts luxury-ball"
        (fun () ->
          options_for (Some "frlg.dex_collection") [ ("ball", "luxury-ball") ])
        "ok sweeper=blastoise shiny=true ball=luxury-ball target=everything \
         census=run game=firered";
      case "options: frlg.dex_collection accepts shiny=true"
        (fun () ->
          options_for (Some "frlg.dex_collection") [ ("shiny", "true") ])
        "ok sweeper=blastoise shiny=true target=everything census=run \
         game=firered";
      case "options: frlg.dex_collection accepts shiny=false"
        (fun () ->
          options_for (Some "frlg.dex_collection") [ ("shiny", "false") ])
        "ok sweeper=blastoise shiny=false target=everything census=run \
         game=firered";
      case "options: frlg.dex_collection refuses invalid shiny"
        (fun () ->
          options_for (Some "frlg.dex_collection") [ ("shiny", "maybe") ])
        "error: --options shiny=maybe: shiny is true | false";
      case "options: frlg.dex_collection refuses master-ball"
        (fun () ->
          options_for (Some "frlg.dex_collection") [ ("ball", "master-ball") ])
        "error: --options ball=master-ball: ball is poke-ball | great-ball | \
         ultra-ball | luxury-ball";
      case "options: frlg.national_dex accepts master-ball"
        (fun () ->
          options_for (Some "frlg.national_dex") [ ("ball", "master-ball") ])
        "ok game=firered ball=master-ball";
      case
        "options: frlg.static_rng defaults to luxury-ball and 99 balls, no \
         target"
        (fun () -> options_for (Some "frlg.static_rng") [])
        "ok ball=luxury-ball balls=99";
      case "options: frlg.static_rng overrides ball, balls, tid, sid"
        (fun () ->
          options_for (Some "frlg.static_rng")
            [
              ("ball", "ultra-ball");
              ("balls", "50");
              ("tid", "12345");
              ("sid", "54321");
            ])
        "ok ball=ultra-ball balls=50 tid=12345 sid=54321";
      case "options: frlg.static_rng refuses unknown option"
        (fun () ->
          options_for (Some "frlg.static_rng") [ ("ball", "master-ball") ])
        "error: --options ball=master-ball: ball is poke-ball | great-ball | \
         ultra-ball | luxury-ball";
      case "options: plza.autostory, none given: the plan's"
        (fun () -> options_for (Some "plza.autostory") [])
        "ok ";
      case "options: plza.autostory accepts Korean"
        (fun () -> options_for (Some "plza.autostory") [ ("language", "ko") ])
        "ok language=ko";
      case "options: plza.autostory refuses unknown language"
        (fun () -> options_for (Some "plza.autostory") [ ("language", "xx") ])
        "error: --options language=xx: language is en | es-ES | es-419 | fr | \
         de | it | ja | ko | zh-Hans | zh-Hant";
      case "options: switch.delete-save requires game"
        (fun () -> options_for (Some "switch.delete-save") [])
        "error: --options game=plza | scarlet | shield | firered is required";
      case "options: switch.delete-save accepts plza"
        (fun () -> options_for (Some "switch.delete-save") [ ("game", "plza") ])
        "ok game=plza";
      case "options: refused for a plan folder no program registers"
        (fun () -> options_for None [ ("item", "x") ])
        "error: --options item: this program takes no options";
      case "run.json fields"
        (fun () ->
          Option.get (R.find "frlg.mail_glitch")
          |> R.run_fields
          |> List.map (fun (k, v) -> k ^ "=" ^ v)
          |> String.concat "; ")
        "game=frlg; game_name=Pokémon FireRed/LeafGreen; \
         program=frlg.mail_glitch; program_name=Mail Glitch; group=Glitch \
         Setup";
      case "console states: plza sweep connects across all 4 steps and wraps"
        (fun () ->
          let state id ?first opts =
            let p = Option.get (R.find id) in
            let o = Result.get_ok (R.check_options (Some p) opts) in
            p.console_states ~first_checkpoint:first o
          in
          let s1 = state "plza.autostory" [] in
          let s2 = state "plza.claim-gifts" [] in
          let s3 = state "pokemon_home.bank-plza" [] in
          let s4 = state "switch.delete-save" [ ("game", "plza") ] in
          let pairs =
            [
              (s1.leaves, s2.starts_on);
              (s2.leaves, s3.starts_on);
              (s3.leaves, s4.starts_on);
              (s4.leaves, s1.starts_on);
            ]
          in
          List.filter_map
            (fun (after, before) -> R.Console_state.mismatch ~after ~before)
            pairs
          |> String.concat "; ")
        "";
      case "console states: skipping delete-save fails wrap-around"
        (fun () ->
          let bank =
            (Option.get (R.find "pokemon_home.bank-plza")).console_states
              ~first_checkpoint:None Run_options.none
          in
          let auto =
            (Option.get (R.find "plza.autostory")).console_states
              ~first_checkpoint:None Run_options.none
          in
          Option.value ~default:"ok"
            (R.Console_state.mismatch ~after:bank.leaves ~before:auto.starts_on))
        "previous step leaves Switch HOME, next step starts on Switch HOME (no \
         plza save)";
    ]
