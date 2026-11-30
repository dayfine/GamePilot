(* The box census before a dex chain (Frlg_actions.Box_census): the generated
   checkpoint 00-box-census (Fly to Celadon, its Center's PC, the census) run as
   a series of its own, its census kept for the save (Census_cache); or, with
   census=reuse, the save's kept census while it is fresh. *)

module L = Frlg_actions.Census_ledger

let ( let* ) = Result.bind
let id = "00-box-census"
let dir_perm = 0o755
let census_option = L.census_option
let skip_field s = [ ("skip_if", `List [ `String s ]) ]
let after_field p = [ ("declared_after", `Assoc [ ("place", `String p) ]) ]

let event ?skip_if ?declared_after id kind action args why =
  let opt f = Option.fold ~none:[] ~some:f in
  `Assoc
    ([ ("id", `String id); ("kind", `String kind); ("action", `String action) ]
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

let census_event lines catch_species =
  event "census" "game_action" "box_census"
    [
      ("shiny_check", strings catch_species);
      ("ledger", `List (List.map L.line_json lines));
    ]
    "Every box and party member, the ledger's species by their summary's star."

let title =
  "From anywhere outdoors: every box and the party read at Celadon's PC, the \
   save unchanged"

let checkpoint lines catch_species =
  `Assoc
    [
      ("id", `String id);
      ("title", `String title);
      ("start", `Assoc [ ("anywhere", `String "outdoors") ]);
      ("events", `List [ fly; to_pc; census_event lines catch_species ]);
    ]

let plan lines catch_species =
  `Assoc
    [
      ("format", `String "gamepilot-checkpoint/1");
      ("game", `String "frlg");
      ("checkpoint", checkpoint lines catch_species);
      ("execution", `Assoc [ ("menu", `String "full") ]);
    ]

let write_plan ~runs_dir lines catch_species =
  let dir = Filename.concat runs_dir (id ^ "-plans") in
  if not (Sys.file_exists dir) then Unix.mkdir dir dir_perm;
  Yojson.Safe.to_file
    (Filename.concat dir (id ^ Plan_dir.plan_suffix))
    (plan lines catch_species);
  dir

let contains part s =
  let n = String.length part in
  let rec at i =
    i + n <= String.length s && (String.sub s i n = part || at (i + 1))
  in
  at 0

(* The census file of the newest census run started at or after [since]. *)
let kept_census ~runs_dir ~since =
  Sys.readdir runs_dir |> Array.to_list
  |> List.filter (contains ("-" ^ id ^ "-"))
  |> List.map (fun d ->
         Filename.concat (Filename.concat runs_dir d) L.file_name)
  |> List.filter_map (fun f ->
         if Sys.file_exists f then Some ((Unix.stat f).st_mtime, f) else None)
  |> List.filter (fun (t, _) -> t >= since)
  |> List.sort compare |> List.rev
  |> function
  | (_, f) :: _ -> Ok f
  | [] -> Error "the box census kept no census.json"

(* mGBA: the census starts from the chain's first start state. *)
let start_state (save : Census_cache.save) =
  match save with
  | Console _ -> Ok ()
  | Mgba_state path when Sys.file_exists path ->
      Ok
        (Run_record.copy_file ~src:path
           ~dst:(Filename.concat (Filename.dirname path) (id ^ ".start.ss")))
  | Mgba_state path -> Error ("no start state " ^ path)

let run_census ?cache_dir ~runs_dir ~run_series save lines catch_species =
  let dir = write_plan ~runs_dir lines catch_species in
  let* () = start_state save in
  let since = Unix.gettimeofday () in
  if run_series ~plan_dir:dir [ id ] <> 0 then
    Error "the box census did not pass"
  else
    let* file = kept_census ~runs_dir ~since in
    Census_cache.store ?dir:cache_dir save ~census_file:file;
    Ok file

let say line = print_endline ("[Census] " ^ line)

let census_file ?cache_dir ~options ~runs_dir ~run_series save lines
    catch_species =
  let run_census = run_census ?cache_dir in
  match
    ( Run_options.find options census_option,
      Census_cache.fresh ?dir:cache_dir save )
  with
  | Some "reuse", Some file ->
      say ("reusing " ^ file ^ ": nothing passed on this save since");
      Ok file
  | Some "reuse", None ->
      say "no census since this save's last pass: walking the boxes";
      run_census ~runs_dir ~run_series save lines catch_species
  | _ -> run_census ~runs_dir ~run_series save lines catch_species

let counts ?cache_dir ~options ~runs_dir ~run_series save lines catch_species =
  let* file =
    census_file ?cache_dir ~options ~runs_dir ~run_series save lines
      catch_species
  in
  let* entries = Census_cache.load file in
  List.iter (fun h -> say (L.have_text h)) (L.tally lines entries);
  Ok (L.shiny_counts lines entries)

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

let filter ?cache_dir ~plan_dir ~options ~runs_dir ~run_series save ids =
  let census = counts ?cache_dir ~options ~runs_dir ~run_series save in
  let* target = Dex_targets.of_options options in
  let* lines = Dex_needs.load_lines ~plan_dir in
  let wanted = Dex_needs.wanted_of lines in
  match target with
  | None -> Ok ids
  | Some mode ->
      let* counts =
        if counts_census mode then
          let* catch = catch_species ~plan_dir ids in
          census lines catch
        else Ok []
      in
      let* kept, skipped =
        Dex_targets.filter_checkpoints ~plan_dir ~wanted ~mode ~counts ids
      in
      List.iter
        (fun (id, why) ->
          Printf.printf "[Checkpoints] %s: skipped (%s)\n%!" id why)
        skipped;
      Ok kept
