module L = Frlg_actions.Census_ledger
module P = Frlg_actions.Living_dex_plan

let ( let* ) = Result.bind
let id = "01-organize"
let batch_option = "batch"
let default_batch = 10
let say line = print_endline ("[LivingDex] " ^ line)

(* A batch's time limit grows with its moves (--options batch sets how many):
   the recorded 10-move batches took 220 to 267 s, at most 27 s a move, so
   45 s a move, and never under the engine's default. *)
let seconds_per_move = 45

let time_limit_s moves =
  max Engine_run.Event_time_limit.default_s
    (seconds_per_move * List.length moves)

let move_event ~intake_box moves =
  let intake =
    Option.fold ~none:[] ~some:(fun b -> [ ("intake_box", `Int b) ]) intake_box
  in
  let args = ("moves", `List (List.map P.move_to_json moves)) :: intake in
  `Assoc
    [
      ("id", `String "move_pokemon");
      ("time_limit_s", `Int (time_limit_s moves));
      ("kind", `String "game_action");
      ("action", `String "move_pokemon");
      ("args", `Assoc args);
      ( "why",
        `String
          "Move batch of Pokemon into living-dex Boxes 8-12 and 5-7 and \
           holding Boxes 1-2." );
    ]

let plan ~intake_box moves =
  let checkpoint =
    `Assoc
      [
        ("id", `String id);
        ("title", `String "Organize one batch of PC boxes facing a PC");
        ("events", `List [ move_event ~intake_box moves ]);
      ]
  in
  `Assoc
    [
      ("format", `String "gamepilot-checkpoint/1");
      ("game", `String "frlg");
      ("checkpoint", checkpoint);
      ("execution", `Assoc [ ("menu", `String "full") ]);
    ]

let batch_size options =
  match Run_options.find options batch_option with
  | Some s -> Option.value ~default:default_batch (int_of_string_opt s)
  | None -> default_batch

let is_living_dex options = Run_options.find options batch_option <> None

let take n xs =
  let rec go acc k = function
    | [] -> (List.rev acc, [])
    | rest when k <= 0 -> (List.rev acc, rest)
    | x :: rest -> go (x :: acc) (k - 1) rest
  in
  go [] n xs

let write_batch_plan ~intake_box moves =
  Census_command.write_temp_plan ~prefix:"gamepilot-living-dex-" ~id
    (plan ~intake_box moves)

let remove_batch_plan = Census_command.remove_temp_plan ~say

let remove_pending path =
  if Sys.file_exists path then
    Result.iter_error
      (fun e -> say ("pending file not removed: " ^ e))
      (Repo_io.File_io.result (fun () -> Sys.remove path))

let write_pending path moves =
  Repo_io.Json_file.write path
    (`Assoc [ ("moves", `List (List.map P.move_to_json moves)) ])

let load_species_order () =
  let* path =
    Repo_io.Repo_files.require
      "src/games/pokemon/frlg/assets/species_names_eng.txt"
  in
  Ok (Frlg_text.Species_names.load path)

let initial_census ?cache_dir ~options ~run_census save =
  let pending = Census_cache.pending_path ?dir:cache_dir save in
  let options =
    if Sys.file_exists pending then (
      say
        "stale pending.json found from an interrupted batch: running fresh \
         census";
      remove_pending pending;
      Run_options.none)
    else options
  in
  Census_command.census ?cache_dir ~shiny_check_all:true ~at_pc:true ~options
    ~run_series:run_census save [] []

let run_one_batch ?cache_dir ~run_batch save entries chunk =
  let pending = Census_cache.pending_path ?dir:cache_dir save in
  let after = P.apply_moves chunk entries in
  let intake_box = P.intake_box after in
  let* plan_files = write_batch_plan ~intake_box chunk in
  let* () = write_pending pending chunk in
  let code = run_batch ~plan_dir:(fst plan_files) [ id ] in
  remove_batch_plan plan_files;
  if code <> 0 then (
    remove_pending pending;
    Ok (Error code))
  else
    let* () = Census_cache.store ?dir:cache_dir save (L.to_census_json after) in
    let* () =
      Living_dex_file.keep
        ?dir:(Dex_folder.of_census_dir cache_dir)
        save
        ~from:
          (Printf.sprintf "living dex batch of %d move(s)" (List.length chunk))
        after
    in
    remove_pending pending;
    Ok (Ok after)

let log_batch batch_no chunk rest =
  say
    (Printf.sprintf "batch %d: %d move(s) (%d remaining after)." batch_no
       (List.length chunk) (List.length rest))

let rec run_batches ?cache_dir ~size ~run_batch save entries batch_no = function
  | [] ->
      say "all moves complete; Boxes 5-12 organized and Boxes 13-14 empty.";
      Ok 0
  | moves ->
      let chunk, rest = take size moves in
      log_batch batch_no chunk rest;
      let* res = run_one_batch ?cache_dir ~run_batch save entries chunk in
      continue_batches ?cache_dir ~size ~run_batch save batch_no rest res

and continue_batches ?cache_dir ~size ~run_batch save batch_no rest = function
  | Error code -> Ok code
  | Ok after ->
      run_batches ?cache_dir ~size ~run_batch save after (batch_no + 1) rest

let run ?cache_dir ~options ~run_census ~run_batch save =
  let* save = save in
  let* species_order = load_species_order () in
  let* entries = initial_census ?cache_dir ~options ~run_census save in
  let* ledger = Dex_needs.load_ledger () in
  let trades = Living_dex_file.trade_steps ledger in
  match P.plan ~species_order ~trades entries with
  | Error (code, msg) -> Error (code ^ ": " ^ msg)
  | Ok [] ->
      say "Boxes 8-12 and 1-2 are already organized (0 moves needed).";
      Ok 0
  | Ok moves ->
      say (Printf.sprintf "planned %d move(s)." (List.length moves));
      run_batches ?cache_dir ~size:(batch_size options) ~run_batch save entries
        1 moves
