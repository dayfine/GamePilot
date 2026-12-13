(* gamepilot home-sync-plan GAME [flags]
   gamepilot home-sync-plan --fold OBSERVATIONS.json [--audit FILE]

   Plans the next sync of the living dex's odd HOME boxes with one game
   (docs/design/HOME-Living-Index-Sync.md) from the dex box layout and the
   slot audit, printed as JSON (Home_living_index.Sync_plan_report) or, with
   --tsv, one row per box. --fold adds one sync's observations (a JSON file, or
   a dex-sync run's story.log, whose "home-sync-observations: " lines hold them)
   to the audit and prints the audit's new TSV. Reads files only. *)

open Home_living_index

let usage =
  "  gamepilot home-sync-plan scarlet|violet|sword|shield [--layout FILE]\n\
  \      [--audit FILE] [--pass-boxes N] [--tsv]\n\
  \  gamepilot home-sync-plan --fold OBSERVATIONS.json|story.log [--audit FILE]\n"

let default_layout = "docs/roadmap/home-swsh-sv-dex-boxes.json"
let default_audit = "docs/roadmap/home-living-index-audit.tsv"
let default_pass_boxes = 32

type flags = {
  game : string option;
  layout : string option;  (** [None]: {!default_layout}, found in the repo. *)
  audit : string option;
      (** A path from the repo root. [None]: {!default_audit} when the repo has
          it, else nothing audited. *)
  pass_boxes : int;
  tsv : bool;
  fold : string option;
}

let defaults =
  {
    game = None;
    layout = None;
    audit = None;
    pass_boxes = default_pass_boxes;
    tsv = false;
    fold = None;
  }

let ( let* ) = Result.bind

(* A flag that takes a value. *)
let set f flag v =
  match (flag, int_of_string_opt v) with
  | "--layout", _ -> Ok { f with layout = Some v }
  | "--audit", _ -> Ok { f with audit = Some v }
  | "--fold", _ -> Ok { f with fold = Some v }
  | "--pass-boxes", Some n when n >= 1 -> Ok { f with pass_boxes = n }
  | "--pass-boxes", _ -> Error ("--pass-boxes takes a positive number, not " ^ v)
  | _ -> Error ("unknown argument " ^ flag)

let rec parse f = function
  | [] -> Ok f
  | "--tsv" :: rest -> parse { f with tsv = true } rest
  | [ flag ] when String.starts_with ~prefix:"--" flag ->
      Error ("unknown argument " ^ flag)
  | flag :: v :: rest when String.starts_with ~prefix:"--" flag ->
      Result.bind (set f flag v) (fun f -> parse f rest)
  | game :: rest when f.game = None -> parse { f with game = Some game } rest
  | _ :: _ -> Error "supply one game"

let read_layout f =
  let* json =
    match f.layout with
    | Some path -> Repo_io.Json_file.read path
    | None -> Repo_io.Repo_files.read_json default_layout
  in
  Home_dex_format.Dex_boxes_decode.layout json

let read_audit f =
  let read path =
    Result.bind (Repo_io.Repo_files.read_bytes path) Slot_audit_format.of_tsv
  in
  match f.audit with
  | Some path -> read path
  | None when Repo_io.Repo_files.locate default_audit <> None ->
      read default_audit
  | None -> Ok Slot_audit.empty

let fold f path =
  let* audit = read_audit f in
  let* text =
    Repo_io.File_io.result (fun () ->
        In_channel.with_open_bin path In_channel.input_all)
  in
  let* game, seen = Slot_audit_format.observations_of_text text in
  print_string (Slot_audit_format.to_tsv (Slot_audit.fold audit game seen));
  Ok 0

let plan f name =
  let* game = Slot_audit.game_of_name name in
  let* layout = read_layout f in
  let* audit = read_audit f in
  let plan = Sync_plan.make layout audit game ~pass_boxes:f.pass_boxes in
  if f.tsv then print_string (Sync_plan_report.tsv plan)
  else print_endline (Yojson.Safe.pretty_to_string (Sync_plan_report.json plan));
  Ok 0

let run f =
  match (f.fold, f.game) with
  | Some path, None -> fold f path
  | Some _, Some _ -> Error "--fold takes its game from the observations file"
  | None, Some name -> plan f name
  | None, None -> Error "supply a game: scarlet, violet, sword or shield"

let main args = Result.bind (parse defaults args) run
