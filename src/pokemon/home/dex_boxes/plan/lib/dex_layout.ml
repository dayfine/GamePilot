let ( let* ) = Result.bind

type section = {
  name : string;
  boxes : int;
  species : int list;
  games : string list;
}

type odd_box_sync = {
  synced_section : string;
  first : int;
  last : int;
  odd_boxes : int list;
}

type t = {
  sections : section list;
  sv_milestones : (string * int) list;
  odd_box_sync : odd_box_sync list;
}

let first_living_box = 21

let odd_box national =
  first_living_box + (2 * ((national - 1) / Home_box.capacity))

let section_names = [ "swsh_sv_overlap"; "swsh_only"; "sv_only" ]

let section_games = function
  | "swsh_sv_overlap" -> Ok [ "sv"; "swsh" ]
  | "swsh_only" -> Ok [ "swsh" ]
  | "sv_only" -> Ok [ "sv" ]
  | name -> Error ("unknown layout section " ^ name)

type target = {
  section : string;
  national : int;
  games : string list;
  place : Home_box.place;
}

let fits target (pokemon : Home_box.pokemon) =
  target.national = pokemon.national
  && List.for_all (fun game -> List.mem game pokemon.games) target.games

type selection = {
  range : int * int;
  targets : target list;
  boxes : int list;
  all_targets : target list;
  odd_boxes : odd_box_sync list;
  milestone : string;
}

let destination_range layout start =
  let total =
    List.fold_left
      (fun n (section : section) -> n + section.boxes)
      0 layout.sections
  in
  let last = start + total - 1 in
  if start < 1 || last > Home_box.box_count then
    Error
      (Printf.sprintf "destination range must fit in HOME boxes 1–%d"
         Home_box.box_count)
  else Ok (start, last)

let section_targets box (section : section) =
  let one i national =
    let place : Home_box.place =
      {
        box = box + (i / Home_box.capacity);
        slot = (i mod Home_box.capacity) + 1;
      }
    in
    { section = section.name; national; games = section.games; place }
  in
  List.mapi one section.species

let targets layout start =
  let add (box, groups) (section : section) =
    (box + section.boxes, section_targets box section :: groups)
  in
  let _, groups = List.fold_left add (start, []) layout.sections in
  List.concat (List.rev groups)

let in_section name = List.filter (fun t -> t.section = name)

let sv_prefix name count targets =
  let sv = in_section "sv_only" targets in
  if count < 0 || count > List.length sv then Error ("invalid milestone " ^ name)
  else
    Ok
      (in_section "swsh_sv_overlap" targets
      @ List.filteri (fun i _ -> i < count) sv)

let milestone_targets layout targets = function
  | "all" -> Ok targets
  | "galar_400" -> Ok (List.filter (fun t -> t.section <> "sv_only") targets)
  | name -> (
      match List.assoc_opt name layout.sv_milestones with
      | None -> Error ("unknown milestone " ^ name)
      | Some count -> sv_prefix name count targets)

let select layout ~start ~milestone =
  let* range = destination_range layout start in
  let all_targets = targets layout start in
  let* targets = milestone_targets layout all_targets milestone in
  let odd_boxes =
    List.filter
      (fun sync ->
        List.exists (fun t -> t.section = sync.synced_section) targets)
      layout.odd_box_sync
  in
  let boxes =
    List.sort_uniq Int.compare
      (List.map (fun t -> t.place.Home_box.box) targets)
  in
  Ok { range; targets; boxes; all_targets; odd_boxes; milestone }
