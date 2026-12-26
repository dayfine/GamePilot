module J = Json_field

type mode =
  | Everything
  | Missing_on_dex
  | Version_exclusive
  | Version_exclusive_uncaught
  | Specific_list of string list

type counts = (string * int) list

let ( let* ) = Result.bind
let default_target_count = 1

type wanted = (string * int) list
type exclusives = { own : string list; other : string list }

let normalize slug = String.lowercase_ascii (String.trim slug)

let count_of counts slug =
  Option.value ~default:0 (List.assoc_opt (normalize slug) counts)

let required_count ~wanted slug =
  Option.value ~default:default_target_count
    (List.assoc_opt (normalize slug) wanted)

let remaining ~wanted ~counts ?target slug =
  let goal = Option.value target ~default:(required_count ~wanted slug) in
  max 0 (goal - count_of counts slug)

let parse_species raw =
  String.split_on_char ',' raw
  |> List.map normalize
  |> List.filter (fun s -> s <> "")

let parse_specific = function
  | None ->
      Error "--options target=specific-list requires --options species=SLUG,..."
  | Some raw -> (
      match parse_species raw with
      | [] -> Error "--options species=... must name at least one species"
      | list -> Ok (Some (Specific_list list)))

let reject_species mode = function
  | None -> Ok (Some mode)
  | Some _ ->
      Error
        "--options species=... is only used with --options target=specific-list"

let of_options options =
  let species = Run_options.find options "species" in
  match Run_options.find options "target" with
  | None -> Ok None
  | Some "everything" -> reject_species Everything species
  | Some "missing-on-dex" -> reject_species Missing_on_dex species
  | Some "version-exclusive" -> reject_species Version_exclusive species
  | Some "version-exclusive-uncaught" ->
      reject_species Version_exclusive_uncaught species
  | Some "specific-list" -> parse_specific species
  | Some other -> Error ("unknown target mode: " ^ other)

let should_run ~wanted ~exclusives:{ own; other } ~mode ~counts = function
  | None -> true
  | Some slug when List.mem (normalize slug) other -> false
  | Some slug -> (
      let s = normalize slug in
      match mode with
      | Everything | Missing_on_dex -> remaining ~wanted ~counts s > 0
      | Version_exclusive -> List.mem s own
      | Version_exclusive_uncaught ->
          List.mem s own && remaining ~wanted ~counts s > 0
      | Specific_list want -> List.mem s want)

let event_species (e : Pokemon_engine.Plan.event) =
  match (e.kind, e.way) with
  | ( Named_action args,
      Some ("wild_rng" | "capture" | "gift_rng" | "static_rng" | "roamer_catch")
    ) -> (
      match J.find "species" args with
      | Some (`String s) when String.trim s <> "" -> Some (normalize s)
      | _ -> None)
  | _ -> None

let plan_species (plan : Pokemon_engine.Plan.t) =
  List.find_map event_species plan.checkpoint.events

let prepared_species (plan : Pokemon_engine.Plan.t) =
  match Option.bind plan.metadata (List.assoc_opt "prepares") with
  | Some (`String s) -> Some (normalize s)
  | Some _ | None -> None

let quota_met_reason ~wanted ~counts species =
  Printf.sprintf "%s already met target (%d/%d shiny) in the box census" species
    (count_of counts species)
    (required_count ~wanted species)

let not_exclusive species = species ^ " is not this save's version exclusive"

let skip_reason ~wanted ~exclusives:{ own; other } ~mode ~counts species =
  match mode with
  | _ when List.mem species other ->
      species ^ " is only in the other game (--options game)"
  | Everything | Missing_on_dex -> quota_met_reason ~wanted ~counts species
  | Version_exclusive -> not_exclusive species
  | Version_exclusive_uncaught ->
      if List.mem species own then quota_met_reason ~wanted ~counts species
      else not_exclusive species
  | Specific_list _ -> species ^ " not in --options species list"

(* The modes that count the census: a catch is planned once per copy. *)
let counts_copies = function
  | Everything | Missing_on_dex | Version_exclusive_uncaught -> true
  | Version_exclusive | Specific_list _ -> false

(* What a chain still owes: each species's copies, planned at the first
   checkpoint that catches it. *)
type owed = {
  kept : string list;
  skipped : (string * string) list;
  planned : (string * string) list;
}

(* The species's copies at this checkpoint, or none when an earlier one has
   them. *)
let plan_copies ~wanted ~counts owed id s =
  match List.assoc_opt s owed.planned with
  | Some at ->
      let why = Printf.sprintf "%s's copies are caught at %s" s at in
      { owed with skipped = (id, why) :: owed.skipped }
  | None ->
      let n = remaining ~wanted ~counts s in
      let kept = List.init n (fun _ -> id) @ owed.kept in
      { owed with kept; planned = (s, id) :: owed.planned }

let copies ~wanted ~mode ~counts owed id = function
  | Some s when counts_copies mode -> plan_copies ~wanted ~counts owed id s
  | Some _ | None -> { owed with kept = id :: owed.kept }

let filter_one ~plan_dir ~wanted ~(exclusives : exclusives) ~mode ~counts owed
    id =
  let* plan = Plan_dir.load_plan ~plan_dir id in
  let species = plan_species plan in
  let serves =
    if Option.is_some species then species else prepared_species plan
  in
  let other_games =
    Option.fold ~none:false ~some:(fun s -> List.mem s exclusives.other) serves
  in
  if (not other_games) && should_run ~wanted ~exclusives ~mode ~counts species
  then Ok (copies ~wanted ~mode ~counts owed id species)
  else
    let name = Option.value serves ~default:id in
    let why = skip_reason ~wanted ~exclusives ~mode ~counts name in
    Ok { owed with skipped = (id, why) :: owed.skipped }

let filter_checkpoints ~plan_dir ~wanted ~exclusives ~mode ~counts ids =
  let step acc id =
    Result.bind acc (fun owed ->
        filter_one ~plan_dir ~wanted ~exclusives ~mode ~counts owed id)
  in
  let none = { kept = []; skipped = []; planned = [] } in
  let* owed = List.fold_left step (Ok none) ids in
  Ok (List.rev owed.kept, List.rev owed.skipped)
