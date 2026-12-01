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

(* FireRed and LeafGreen Kanto / Sevii version-exclusive species slugs. *)
let version_exclusives =
  [
    (* FireRed *)
    "ekans";
    "arbok";
    "oddish";
    "gloom";
    "vileplume";
    "psyduck";
    "golduck";
    "growlithe";
    "arcanine";
    "shellder";
    "cloyster";
    "electabuzz";
    "scyther";
    "qwilfish";
    "delibird";
    "skarmory";
    "wooper";
    "quagsire";
    "murkrow";
    (* LeafGreen *)
    "sandshrew";
    "sandslash";
    "vulpix";
    "ninetales";
    "bellsprout";
    "weepinbell";
    "victreebel";
    "slowpoke";
    "slowbro";
    "staryu";
    "starmie";
    "magmar";
    "pinsir";
    "magby";
    "marill";
    "azumarill";
    "misdreavus";
    "sneasel";
    "remoraid";
    "octillery";
    "mantine";
  ]

type wanted = (string * int) list

let normalize slug = String.lowercase_ascii (String.trim slug)
let is_version_exclusive slug = List.mem (normalize slug) version_exclusives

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

let should_run ~wanted ~mode ~counts = function
  | None -> true
  | Some slug -> (
      let s = normalize slug in
      match mode with
      | Everything | Missing_on_dex -> remaining ~wanted ~counts s > 0
      | Version_exclusive -> is_version_exclusive s
      | Version_exclusive_uncaught ->
          is_version_exclusive s && remaining ~wanted ~counts s > 0
      | Specific_list want -> List.mem s want)

let event_species (e : Pokemon_engine.Plan.event) =
  match (e.kind, e.way) with
  | Named_action args, Some ("wild_rng" | "capture" | "gift_rng" | "static_rng")
    -> (
      match J.find "species" args with
      | Some (`String s) when String.trim s <> "" -> Some (normalize s)
      | _ -> None)
  | _ -> None

let plan_species (plan : Pokemon_engine.Plan.t) =
  List.find_map event_species plan.checkpoint.events

let quota_met_reason ~wanted ~counts species =
  Printf.sprintf "%s already met target (%d/%d shiny) in the box census" species
    (count_of counts species)
    (required_count ~wanted species)

let skip_reason ~wanted ~mode ~counts species =
  match mode with
  | Everything | Missing_on_dex -> quota_met_reason ~wanted ~counts species
  | Version_exclusive -> species ^ " is not a version exclusive"
  | Version_exclusive_uncaught ->
      if is_version_exclusive species then
        quota_met_reason ~wanted ~counts species
      else species ^ " is not a version exclusive"
  | Specific_list _ -> species ^ " not in --options species list"

let filter_one ~plan_dir ~wanted ~mode ~counts (kept, skipped) id =
  let* plan = Plan_dir.load_plan ~plan_dir id in
  let species = plan_species plan in
  if should_run ~wanted ~mode ~counts species then Ok (id :: kept, skipped)
  else
    let name = Option.value species ~default:id in
    Ok (kept, (id, skip_reason ~wanted ~mode ~counts name) :: skipped)

let filter_checkpoints ~plan_dir ~wanted ~mode ~counts ids =
  let step acc id =
    Result.bind acc (fun pair ->
        filter_one ~plan_dir ~wanted ~mode ~counts pair id)
  in
  let* kept, skipped = List.fold_left step (Ok ([], [])) ids in
  Ok (List.rev kept, List.rev skipped)
