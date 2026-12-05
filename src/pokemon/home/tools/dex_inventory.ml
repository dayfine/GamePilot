module Field = Json_field

let ( let* ) = Result.bind
let capacity = 30
let columns = 6
let home_boxes = 300
let paired_end = 70
let transfer_start = 241
let transfer_end = 260

type place = { box : int; slot : int }
type pokemon = { national : int; form : string; games : string list }
type observation = Unknown | Empty | Occupied of pokemon

type target = {
  section : string;
  national : int;
  games : string list;
  place : place;
}

type move = { target : target; source : place; pokemon : pokemon }

type section = {
  name : string;
  boxes : int;
  species : int list;
  games : string list;
}

type layout = { sections : section list; sv_milestones : (string * int) list }

let range first last = List.init (max 0 (last - first + 1)) (( + ) first)

let sources =
  range transfer_start transfer_end
  @ List.init (paired_end / 2) (fun i -> 2 * (i + 1))

let rec split count items =
  match (count, items) with
  | 0, _ | _, [] -> ([], items)
  | _, value :: rest ->
      let group, remaining = split (count - 1) rest in
      (value :: group, remaining)

let rec map_result f = function
  | [] -> Ok []
  | value :: rest ->
      let* value = f value in
      let* rest = map_result f rest in
      Ok (value :: rest)

let games_for = function
  | "swsh_sv_overlap" -> Ok [ "sv"; "swsh" ]
  | "swsh_only" -> Ok [ "swsh" ]
  | "sv_only" -> Ok [ "sv" ]
  | name -> Error ("unknown layout section " ^ name)

let read_section ~where fields =
  let* name = Field.string ~where "name" fields in
  let* games = games_for name in
  let* boxes = Field.int ~where "boxes" fields in
  let* numbers = Field.field ~where "national_dex_numbers" fields in
  let number = function
    | `Int n when n > 0 -> Ok n
    | _ -> Error (where ^ "expected positive National Dex numbers")
  in
  match numbers with
  | `List numbers ->
      let* species = map_result number numbers in
      if boxes <> (List.length species + capacity - 1) / capacity then
        Error (where ^ "box count does not fit species list")
      else Ok { name; boxes; species; games }
  | _ -> Error (where ^ "expected an array of National Dex numbers")

let read_milestone (name, value) =
  let where = name ^ "." in
  let* fields = Field.as_object where value in
  let* count = Field.int ~where "end_index" fields in
  Ok (name, count)

let read_milestones ~where fields =
  let* name = Field.string ~where "name" fields in
  if name = "sv_only" then
    let* entries = Field.entries ~where "milestones" fields in
    map_result read_milestone entries
  else Ok []

let read_layout json =
  let where = "layout." in
  let* fields = Field.as_object where json in
  let* sections = Field.records ~where "sections" fields read_section in
  let* milestones = Field.records ~where "sections" fields read_milestones in
  let species = List.concat_map (fun section -> section.species) sections in
  if
    List.map (fun section -> section.name) sections
    <> [ "swsh_sv_overlap"; "swsh_only"; "sv_only" ]
    || List.length species <> List.length (List.sort_uniq Int.compare species)
  then Error "expected three ordered layout sections with distinct species"
  else Ok { sections; sv_milestones = List.concat milestones }

let destination_range layout start =
  let total =
    List.fold_left (fun n section -> n + section.boxes) 0 layout.sections
  in
  let last = start + total - 1 in
  if start <= paired_end || start > home_boxes - total + 1 then
    Error "destination range must fit in HOME boxes 71–300"
  else if start <= transfer_end && last >= transfer_start then
    Error "destination range overlaps HOME boxes 241–260"
  else Ok (start, last)

let targets layout start =
  let add_section (box, groups) section =
    let one i national =
      let place = { box = box + (i / capacity); slot = (i mod capacity) + 1 } in
      { section = section.name; national; games = section.games; place }
    in
    (box + section.boxes, List.mapi one section.species :: groups)
  in
  let _, groups = List.fold_left add_section (start, []) layout.sections in
  List.concat (List.rev groups)

let sv_prefix name count targets =
  let overlap = List.filter (fun t -> t.section = "swsh_sv_overlap") targets in
  let sv = List.filter (fun t -> t.section = "sv_only") targets in
  if count < 0 || count > List.length sv then Error ("invalid milestone " ^ name)
  else Ok (overlap @ fst (split count sv))

let milestone_targets layout targets = function
  | "all" -> Ok targets
  | "galar_400" -> Ok (List.filter (fun t -> t.section <> "sv_only") targets)
  | name -> (
      match List.assoc_opt name layout.sv_milestones with
      | None -> Error ("unknown milestone " ^ name)
      | Some count -> sv_prefix name count targets)

let show_place place =
  Printf.sprintf "HOME box %d, slot %d" place.box place.slot

let read_pokemon place json =
  let where = show_place place ^ ": " in
  let* fields = Field.as_object where json in
  let* national = Field.int ~where "national_dex" fields in
  let* form = Field.string ~where "form" fields in
  let* games = Field.field ~where "games" fields in
  let* games = Field.strings (where ^ "games") games in
  if
    national < 1
    || String.trim form = ""
    || List.exists (fun game -> game <> "sv" && game <> "swsh") games
  then Error (where ^ "expected a National Dex number, form, and verified games")
  else Ok { national; form; games = List.sort_uniq String.compare games }

let reviewed_source place fields review =
  let where = show_place place ^ ": " in
  let* pokemon = read_pokemon place review in
  let* national = Field.int ~where "national_dex" fields in
  let* violet_blocked =
    Field.bool_or ~where ~default:false "violet_blocked" fields
  in
  if national <> pokemon.national then
    Error (where ^ "reviewed National Dex number differs from source audit")
  else
    let games =
      if violet_blocked then List.filter (( <> ) "sv") pokemon.games
      else pokemon.games
    in
    Ok (Occupied { pokemon with games })

let read_source_audit place fields =
  match Field.find "review" fields with
  | None -> Ok Unknown
  | Some review -> reviewed_source place fields review

let read_slot place = function
  | `Null -> Ok Empty
  | `String "unknown" -> Ok Unknown
  | `Assoc fields
    when List.mem place.box sources && Field.has "violet_blocked" fields ->
      read_source_audit place fields
  | json ->
      Result.map (fun pokemon -> Occupied pokemon) (read_pokemon place json)

let read_box fields box =
  match Field.find (string_of_int box) fields with
  | None -> Ok (box, Array.make capacity Unknown)
  | Some (`List slots) when List.length slots = capacity ->
      let numbered =
        List.mapi (fun i slot -> ({ box; slot = i + 1 }, slot)) slots
      in
      let* slots =
        map_result (fun (place, json) -> read_slot place json) numbered
      in
      Ok (box, Array.of_list slots)
  | Some _ ->
      Error (Printf.sprintf "HOME box %d: expected %d slots" box capacity)

let read_inventory json boxes =
  let* fields = Field.as_object "HOME inventory" json in
  map_result (read_box fields) boxes

let observe boxes place =
  match List.assoc_opt place.box boxes with
  | Some slots -> slots.(place.slot - 1)
  | None -> Unknown

let compatible (target : target) (pokemon : pokemon) =
  target.national = pokemon.national
  && List.for_all (fun game -> List.mem game pokemon.games) target.games

let index_spare by_species boxes box slot =
  let place = { box; slot } in
  match observe boxes place with
  | Empty | Unknown -> ()
  | Occupied pokemon ->
      let earlier =
        Option.value (Hashtbl.find_opt by_species pokemon.national) ~default:[]
      in
      Hashtbl.replace by_species pokemon.national ((place, pokemon) :: earlier)

let candidates boxes =
  let by_species = Hashtbl.create capacity in
  let slots = List.rev (range 1 capacity) in
  let index_box box = List.iter (index_spare by_species boxes box) slots in
  List.iter index_box (List.rev sources);
  fun (target : target) ->
    Option.bind
      (Hashtbl.find_opt by_species target.national)
      (List.find_opt (fun (_, pokemon) -> compatible target pokemon))
