(* gamepilot home-dex-boxes INVENTORY.json --destination-start BOX [flags]

   Plans the next Pokémon HOME transfers for the SwSh + SV dex box layout
   (docs/roadmap/home-swsh-sv-dex-boxes.md) from a reading of HOME's boxes
   (Home_dex_format.Dex_boxes_decode): the spares that fill empty target slots
   (Home_dex_plan.Spare_moves) and their route in batches
   (Home_dex_plan.Batch_route), printed as JSON (Home_dex_format.Dex_boxes_report).
   --verify-after checks one batch against a reading taken after it
   (Home_dex_plan.Batch_check) and exits 1 when it failed; --audit-missing lists
   the targets still missing from a reading of the destination boxes alone
   (Home_dex_plan.Missing_targets). Reads files only: the console is driven by
   hand. *)

open Home_dex_plan

let usage =
  "  gamepilot home-dex-boxes INVENTORY.json --destination-start BOX\n\
  \      [--layout FILE] [--source-boxes LIST] [--milestone NAME]\n\
  \      [--limit N] [--batch-size N] [--verify-after FILE [--verify-batch N]]\n\
  \      [--audit-missing]\n"

let default_layout = "docs/roadmap/home-swsh-sv-dex-boxes.json"

type flags = {
  inventory : string option;
  layout : string option;  (** [None]: {!default_layout}, found in the repo. *)
  destination : int option;
  source_boxes : string;
  milestone : string;
  limit : int option;
  batch_size : int;
  audit : bool;
  after : string option;
  batch : int;
}

let defaults =
  {
    inventory = None;
    layout = None;
    destination = None;
    source_boxes = Source_boxes.default;
    milestone = "all";
    limit = None;
    batch_size = Batch_route.default_batch_size;
    audit = false;
    after = None;
    batch = 1;
  }

let number flag value set =
  match int_of_string_opt value with
  | Some n -> Ok (set n)
  | None -> Error (Printf.sprintf "%s takes a number, not %s" flag value)

let rec parse f = function
  | [] -> Ok f
  | "--audit-missing" :: rest -> parse { f with audit = true } rest
  | "--layout" :: v :: rest -> parse { f with layout = Some v } rest
  | "--source-boxes" :: v :: rest -> parse { f with source_boxes = v } rest
  | "--milestone" :: v :: rest -> parse { f with milestone = v } rest
  | "--verify-after" :: v :: rest -> parse { f with after = Some v } rest
  | (("--destination-start" | "--limit" | "--batch-size" | "--verify-batch") as
     flag)
    :: v :: rest ->
      Result.bind (number flag v (set_number f flag)) (fun f -> parse f rest)
  | a :: _ when String.starts_with ~prefix:"--" a ->
      Error ("unknown argument " ^ a)
  | path :: rest when f.inventory = None ->
      parse { f with inventory = Some path } rest
  | _ :: _ -> Error "supply one inventory JSON file"

and set_number f flag n =
  match flag with
  | "--destination-start" -> { f with destination = Some n }
  | "--limit" -> { f with limit = Some n }
  | "--batch-size" -> { f with batch_size = n }
  | _ -> { f with batch = n }

let ( let* ) = Result.bind

let validate f =
  let capacity = Home_box.capacity in
  match (f.inventory, f.destination) with
  | None, _ -> Error "supply one inventory JSON file"
  | _, None -> Error "--destination-start is required"
  | Some inventory, Some start ->
      if f.batch_size < 1 || f.batch_size > capacity then
        Error (Printf.sprintf "--batch-size must be in 1..%d" capacity)
      else if Option.value f.limit ~default:1 < 1 then
        Error "--limit must be positive"
      else if f.audit && (f.limit <> None || f.after <> None) then
        Error
          "--audit-missing cannot be combined with --limit or --verify-after"
      else Ok (inventory, start)

let read_layout f =
  let* json =
    match f.layout with
    | Some path -> Repo_io.Json_file.read path
    | None -> Repo_io.Repo_files.read_json default_layout
  in
  Home_dex_format.Dex_boxes_decode.layout json

let read_boxes ~source_boxes path boxes =
  let* json = Repo_io.Json_file.read path in
  Home_dex_format.Dex_boxes_decode.inventory ~source_boxes ~boxes json

let print json = print_endline (Yojson.Safe.pretty_to_string json)

let audit ~source_boxes inventory (selection : Dex_layout.selection) =
  let* observed = read_boxes ~source_boxes inventory selection.boxes in
  let* missing = Missing_targets.find observed selection in
  print (Home_dex_format.Dex_boxes_report.missing selection missing);
  Ok 0

let check_batch f ~source_boxes selection moves route after =
  let* batch = Batch_check.batch route f.batch in
  let* observed = read_boxes ~source_boxes after (Batch_check.boxes batch) in
  let failures = Batch_check.check batch observed in
  print
    (Home_dex_format.Dex_boxes_report.checked_plan selection moves route
       ~batch_number:f.batch batch failures);
  Ok (if failures = [] then 0 else 1)

let plan f ~source_boxes inventory (selection : Dex_layout.selection) =
  let* observed =
    read_boxes ~source_boxes inventory (source_boxes @ selection.boxes)
  in
  let moves =
    Spare_moves.find ~source_boxes observed selection ~limit:f.limit
  in
  let route = Batch_route.route ~limit:f.batch_size moves.moves in
  match f.after with
  | None ->
      print (Home_dex_format.Dex_boxes_report.plan selection moves route);
      Ok 0
  | Some after -> check_batch f ~source_boxes selection moves route after

let run f =
  let* inventory, start = validate f in
  let* source_boxes = Source_boxes.parse f.source_boxes in
  let* layout = read_layout f in
  let* selection =
    Dex_layout.select layout ~source_boxes ~start ~milestone:f.milestone
  in
  if f.audit then audit ~source_boxes inventory selection
  else plan f ~source_boxes inventory selection

let main args = Result.bind (parse defaults args) run
