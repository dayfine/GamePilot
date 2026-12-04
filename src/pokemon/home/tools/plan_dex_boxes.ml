let ( let* ) = Result.bind

type config = {
  layout : string;
  inventory : string;
  destination : int;
  milestone : string;
  limit : int option;
  batch_size : int;
  audit : bool;
  after : string option;
  batch : int;
}

let options layout destination milestone limit batch_size audit after batch =
  [
    ("--layout", Arg.Set_string layout, "Path to the roadmap layout JSON");
    ( "--destination-start",
      Arg.Set_int destination,
      "First destination HOME box (required)" );
    ( "--milestone",
      Arg.Set_string milestone,
      "all, galar_400, kitakami_150, kitakami_150_blueberry_200, full_dlc, or \
       full_sv" );
    ( "--limit",
      Arg.Int (fun n -> limit := Some n),
      "Cap the number of planned moves" );
    ( "--batch-size",
      Arg.Set_int batch_size,
      "Maximum moves per batch (default 10)" );
    ( "--audit-missing",
      Arg.Set audit,
      "Read only destination slots and list unfilled targets" );
    ( "--verify-after",
      Arg.String (fun path -> after := Some path),
      "Verify against a fresh inventory" );
    ( "--verify-batch",
      Arg.Set_int batch,
      "Batch to verify with --verify-after (default 1)" );
  ]

let parse_args () =
  let layout = ref "../docs/roadmap/home-swsh-sv-dex-boxes.json" in
  let inventory = ref [] in
  let destination = ref 0 in
  let milestone = ref "all" in
  let limit = ref None in
  let batch_size = ref Dex_route.default_batch_size in
  let audit = ref false in
  let after = ref None in
  let batch = ref 1 in
  let specs =
    options layout destination milestone limit batch_size audit after batch
  in
  Arg.parse specs
    (fun path -> inventory := path :: !inventory)
    "Usage: plan_dex_boxes.exe INVENTORY.json --destination-start BOX [OPTIONS]";
  match !inventory with
  | [ inventory ] ->
      Ok
        {
          layout = !layout;
          inventory;
          destination = !destination;
          milestone = !milestone;
          limit = !limit;
          batch_size = !batch_size;
          audit = !audit;
          after = !after;
          batch = !batch;
        }
  | _ -> Error "supply one inventory JSON file"

let validate config =
  if config.destination = 0 then Error "--destination-start is required"
  else if config.batch_size < 1 || config.batch_size > Dex_inventory.capacity
  then
    Error
      (Printf.sprintf "--batch-size must be in 1..%d" Dex_inventory.capacity)
  else if Option.value config.limit ~default:1 < 1 then
    Error "--limit must be positive"
  else if config.audit && (config.limit <> None || config.after <> None) then
    Error "--audit-missing cannot be combined with --limit or --verify-after"
  else Ok ()

let run config =
  let* () = validate config in
  let* json = Repo_io.Json_file.read config.layout in
  let* layout = Dex_inventory.read_layout json in
  let* selection =
    Dex_report.selection layout config.destination config.milestone
  in
  let* inventory = Repo_io.Json_file.read config.inventory in
  if config.audit then
    Result.map (fun json -> (true, json)) (Dex_report.audit selection inventory)
  else
    let* plan =
      Dex_report.plan selection inventory ~limit:config.limit
        ~batch_size:config.batch_size
    in
    match config.after with
    | None -> Ok (true, plan.json)
    | Some filename ->
        let* after = Repo_io.Json_file.read filename in
        Dex_report.verify plan ~batch_number:config.batch after

let () =
  match Result.bind (parse_args ()) run with
  | Error error ->
      Printf.eprintf "plan_dex_boxes: %s\n" error;
      exit 2
  | Ok (passed, json) ->
      print_endline (Yojson.Safe.pretty_to_string json);
      if not passed then exit 1
