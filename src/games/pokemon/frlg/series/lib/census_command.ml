(* The box census before a dex chain (Frlg_actions.Box_census): the generated
   checkpoint 00-box-census (Fly to Celadon, its Center's PC, the census) run as
   a series of its own, its census kept for the save (Census_cache); or, with
   census=reuse, the save's kept census while it is fresh. *)

module L = Frlg_actions.Census_ledger

let ( let* ) = Result.bind
let id = "00-box-census"
let say line = print_endline ("[Census] " ^ line)
let census_option = L.census_option
let skip_field s = [ ("skip_if", `List [ `String s ]) ]
let after_field p = [ ("declared_after", `Assoc [ ("place", `String p) ]) ]
let limit_field s = [ ("time_limit_s", `Int s) ]

let event ?skip_if ?declared_after ?time_limit_s id kind action args why =
  let opt f = Option.fold ~none:[] ~some:f in
  `Assoc
    ([ ("id", `String id); ("kind", `String kind); ("action", `String action) ]
    @ opt limit_field time_limit_s
    @ [ ("args", `Assoc args) ]
    @ opt skip_field skip_if
    @ opt after_field declared_after
    @ [ ("why", `String why) ])

let strings l = `List (List.map (fun s -> `String s) l)

let fly =
  event ~skip_if:"on_map:CeladonCity" ~declared_after:"celadon_center_outside"
    "fly_celadon" "game_action" "fly"
    [ ("town", `String "CeladonCity") ]
    "Fly to Celadon City."

let to_pc =
  let target = `Assoc [ ("place", `String "celadon_center_pc") ] in
  event "to_pc" "route" "run" [ ("target", target) ] "To Celadon's PC."

(* A full census opens every boxed Pokémon's summary: about 20 minutes on the
   Switch for 14 boxes, so 40 minutes, past the engine's default. *)
let census_time_limit_s = 2400

let census_event ~shiny_check_all lines catch_species =
  let check =
    if shiny_check_all then `String "all" else strings catch_species
  in
  event ~time_limit_s:census_time_limit_s "census" "game_action" "box_census"
    [ ("shiny_check", check); ("ledger", `List (List.map L.line_json lines)) ]
    "Every box and party member, the ledger's species by their summary's star."

let title =
  "From anywhere outdoors: every box and the party read at Celadon's PC, the \
   save unchanged"

let checkpoint ~shiny_check_all ~at_pc lines catch_species =
  let c = census_event ~shiny_check_all lines catch_species in
  let start =
    if at_pc then []
    else [ ("start", `Assoc [ ("anywhere", `String "outdoors") ]) ]
  in
  let events = if at_pc then [ c ] else [ fly; to_pc; c ] in
  `Assoc
    ([ ("id", `String id); ("title", `String title) ]
    @ start
    @ [ ("events", `List events) ])

let plan_with ~shiny_check_all ~at_pc lines catch_species =
  `Assoc
    [
      ("format", `String "gamepilot-checkpoint/1");
      ("game", `String "frlg");
      ("checkpoint", checkpoint ~shiny_check_all ~at_pc lines catch_species);
      ("execution", `Assoc [ ("menu", `String "full") ]);
    ]

let plan lines catch_species =
  plan_with ~shiny_check_all:false ~at_pc:false lines catch_species

let write_temp_plan ~prefix ~id json =
  let* dir = Repo_io.File_io.result (fun () -> Filename.temp_dir prefix "") in
  let file = Filename.concat dir (id ^ Plan_dir.plan_suffix) in
  let* () = Repo_io.Json_file.write file json in
  Ok (dir, file)

let remove_temp_plan ~say (dir, file) =
  Result.iter_error
    (fun e -> say ("plan folder not removed: " ^ e))
    (Repo_io.File_io.result (fun () ->
         Sys.remove file;
         Sys.rmdir dir))

(* A plan folder of the census's own: two consoles' census runs at once cannot
   cross. *)
let write_plan ~shiny_check_all ~at_pc lines catch_species =
  write_temp_plan ~prefix:"gamepilot-census-" ~id
    (plan_with ~shiny_check_all ~at_pc lines catch_species)

let remove_plan = remove_temp_plan ~say

let save ~states ~console_id ~from_id (backend : Daemon_process.backend) :
    (Census_cache.save, string) result =
  match (backend, console_id) with
  | Switch _, Some id -> Ok (Console id)
  | Switch _, None -> Error "the box census needs the console's id"
  | Mgba _, _ ->
      Ok (Mgba_state (Filename.concat states (from_id ^ ".start.ss")))

let copy_start path =
  Run_record.copy_file ~src:path
    ~dst:(Filename.concat (Filename.dirname path) (id ^ ".start.ss"))

(* mGBA: the census starts from the chain's first start state. *)
let start_state (save : Census_cache.save) =
  match save with
  | Console _ -> Ok ()
  | Mgba_state path when Sys.file_exists path ->
      Repo_io.File_io.result (fun () -> copy_start path)
  | Mgba_state path -> Error ("no start state " ^ path)

(* The Pokémon the census run logged ({!L.entry_line}). *)
let census_of_run record =
  let* text =
    Repo_io.File_io.result (fun () ->
        In_channel.with_open_bin
          (Run_record.path record "story.log")
          In_channel.input_all)
  in
  match L.entries_of_log (String.split_on_char '\n' text) with
  | [] -> Error "the box census logged no Pokémon"
  | entries -> Ok entries

(* What the save has, kept beside the census (Dex_have); a given census folder
   (a test's) keeps it under that folder. *)
let store_have ?cache_dir save record entries =
  let dir = Option.map (fun d -> Filename.concat d "dex") cache_dir in
  let from = Run_record.path record L.file_name in
  let have =
    Dex_have.of_entries ~save ~read_at:(Dex_have.utc_now ()) ~from entries
  in
  let* () = Dex_have.store ?dir save have in
  say ("kept what the save has: " ^ Dex_have.path ?dir save);
  Ok ()

let run_census ?cache_dir ~shiny_check_all ~at_pc ~run_series save lines
    catch_species =
  let* plan = write_plan ~shiny_check_all ~at_pc lines catch_species in
  let record =
    let* () = start_state save in
    Option.to_result ~none:"the box census did not pass"
      (run_series ~plan_dir:(fst plan) [ id ])
  in
  remove_plan plan;
  let* record = record in
  let* entries = census_of_run record in
  let json = L.to_census_json entries in
  let* () = Repo_io.Json_file.write (Run_record.path record L.file_name) json in
  let* () = Census_cache.store ?dir:cache_dir save json in
  let* () = store_have ?cache_dir save record entries in
  Ok entries

let census ?cache_dir ?(shiny_check_all = false) ?(at_pc = false) ~options
    ~run_series save lines catch_species =
  let run () =
    run_census ?cache_dir ~shiny_check_all ~at_pc ~run_series save lines
      catch_species
  in
  match
    ( Run_options.find options census_option,
      Census_cache.fresh ?dir:cache_dir save )
  with
  | Some "reuse", Some file ->
      say ("reusing " ^ file ^ ": nothing passed on this save since");
      Census_cache.load file
  | Some "reuse", None ->
      say "no census since this save's last pass: walking the boxes";
      run ()
  | _ -> run ()

let short_text save lines entries =
  let have = Dex_have.of_entries ~save ~read_at:"" ~from:"" entries in
  Printf.sprintf "%d of %d lines short of their wanted count"
    (List.length (Dex_have.short lines have))
    (List.length lines)

let entries ?cache_dir ~options ~run_series save lines catch_species =
  let* save = save in
  let* entries =
    census ?cache_dir ~options ~run_series save lines catch_species
  in
  List.iter (fun h -> say (L.have_text h)) (L.tally lines entries);
  say (short_text save lines entries);
  if L.unread entries > 0 then say (L.unread_text (L.unread entries));
  Ok entries

(* The chain's catch species: the census reads their star too. *)
let catch_species ~plan_dir ids =
  let* plans =
    List.fold_left
      (fun acc id ->
        let* acc = acc in
        let* p = Plan_dir.load_plan ~plan_dir id in
        Ok (p :: acc))
      (Ok []) ids
  in
  Ok (List.sort_uniq compare (List.filter_map Dex_targets.plan_species plans))

(* The modes that count what the save holds: the box census first. *)
let counts_census = function
  | Dex_targets.Everything | Missing_on_dex | Version_exclusive_uncaught -> true
  | Version_exclusive | Specific_list _ -> false

(* A program with no census option (frlg.gift_rng, frlg.static_rng) has a
   [target] of its own: the species, not a dex mode. *)
let dex_target options =
  match Run_options.find options census_option with
  | None -> Ok None
  | Some _ -> Dex_targets.of_options options

(* A checkpoint kept more than once catches that many copies. *)
let say_copies kept =
  let say_one id =
    match List.length (List.filter (( = ) id) kept) with
    | 1 -> ()
    | n -> Printf.printf "[Checkpoints] %s: %d copies to catch\n%!" id n
  in
  List.iter say_one (List.sort_uniq compare kept)

(* {1 What each copy becomes} A line's copies fill the stages the census
   lacks, its species first; one meant for a later stage runs with --options
   evolve, the line's steps up to that stage. *)

let owns entries s =
  List.exists
    (fun (e : Frlg_actions.Box_census_steps.entry) ->
      e.species = Some s && e.shiny = Some true)
    entries

let stage_options ~options id paths stage =
  let module E = Frlg_actions.Evolve_catch in
  match List.assoc_opt stage paths with
  | None -> options
  | Some steps ->
      let evolve = E.to_text steps and traded = E.by_hand steps <> steps in
      Printf.printf "[Checkpoints] %s: a copy for %s (evolve=%s%s)\n%!" id stage
        evolve
        (if traded then ", then a trade" else "");
      if evolve = "" then options
      else Run_options.set options E.declared.key evolve

(* The k-th copy of [id]: the k-th stage its line lacks, else the species. *)
let copy_options ~plan_dir ~options ledger entries id k =
  let* plan = Plan_dir.load_plan ~plan_dir id in
  let of_line (e : Dex_needs.entry) =
    Dex_targets.plan_species plan = Some e.line.species
  in
  match List.find_opt of_line ledger with
  | None -> Ok options
  | Some { line = l; paths; _ } -> (
      let lacking =
        List.filter (fun s -> not (owns entries s)) (l.species :: l.also)
      in
      match List.nth_opt lacking k with
      | Some stage -> Ok (stage_options ~options id paths stage)
      | None -> Ok options)

let with_copies ~plan_dir ~options ledger entries kept =
  let step acc id =
    let* seen, chain = acc in
    let k = List.length (List.filter (( = ) id) seen) in
    let* o = copy_options ~plan_dir ~options ledger entries id k in
    Ok (id :: seen, (id, o) :: chain)
  in
  Result.map (fun (_, c) -> List.rev c) (List.fold_left step (Ok ([], [])) kept)

let filter ?cache_dir ~plan_dir ~options ~run_series save ids =
  let census = entries ?cache_dir ~options ~run_series save in
  let* target = dex_target options in
  let* game = Dex_needs.game_of_options options in
  let* ledger = Dex_needs.load_ledger ~game () in
  let lines = Dex_needs.lines_of ledger in
  let wanted = Dex_needs.wanted_of lines in
  match target with
  | None -> Ok (List.map (fun id -> (id, options)) ids)
  | Some mode ->
      say (Dex_needs.totals_text ledger);
      let* held =
        if counts_census mode then
          let* catch = catch_species ~plan_dir ids in
          census lines catch
        else Ok []
      in
      let counts = L.shiny_counts lines held in
      let* exclusives = Dex_needs.exclusives game in
      let* kept, skipped =
        Dex_targets.filter_checkpoints ~plan_dir ~wanted ~exclusives ~mode
          ~counts ids
      in
      List.iter
        (fun (id, why) ->
          Printf.printf "[Checkpoints] %s: skipped (%s)\n%!" id why)
        skipped;
      say_copies kept;
      with_copies ~plan_dir ~options ledger held kept
