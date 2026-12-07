open Home_dex_plan
module Field = Json_field

let ( let* ) = Result.bind

let read_section ~where fields : (Dex_layout.section, string) result =
  let* name = Field.string ~where "name" fields in
  let* games = Dex_layout.section_games name in
  let* boxes = Field.int ~where "boxes" fields in
  let* numbers = Field.field ~where "national_dex_numbers" fields in
  let number = function
    | `Int n when n > 0 -> Ok n
    | _ -> Error (where ^ "expected positive National Dex numbers")
  in
  match numbers with
  | `List numbers ->
      let* species = Field.map_list number numbers in
      let capacity = Home_box.capacity in
      if boxes <> (List.length species + capacity - 1) / capacity then
        Error (where ^ "box count does not fit species list")
      else Ok { Dex_layout.name; boxes; species; games }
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
    Field.map_list read_milestone entries
  else Ok []

let layout json =
  let where = "layout." in
  let* fields = Field.as_object where json in
  let* sections = Field.records ~where "sections" fields read_section in
  let* milestones = Field.records ~where "sections" fields read_milestones in
  let species =
    List.concat_map (fun (s : Dex_layout.section) -> s.species) sections
  in
  if
    List.map (fun (s : Dex_layout.section) -> s.name) sections
    <> Dex_layout.section_names
    || List.length species <> List.length (List.sort_uniq Int.compare species)
  then Error "expected three ordered layout sections with distinct species"
  else Ok { Dex_layout.sections; sv_milestones = List.concat milestones }

let read_pokemon place json : (Home_box.pokemon, string) result =
  let where = Home_box.show_place place ^ ": " in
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
  else
    Ok { Home_box.national; form; games = List.sort_uniq String.compare games }

(* A reviewed source audit record: the review, without SV when Violet's box
   refused this copy. *)
let reviewed_source place fields review =
  let where = Home_box.show_place place ^ ": " in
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
    Ok (Home_box.Occupied { pokemon with games })

(* A source audit record: [national_dex] and [violet_blocked] as a scan saw
   them and, once the copy was checked in HOME, a [review] (a Pokémon). An
   unreviewed record is unread. *)
let read_source_audit place fields =
  match Field.find "review" fields with
  | None -> Ok Home_box.Unknown
  | Some review -> reviewed_source place fields review

let read_slot ~source_boxes (place : Home_box.place) = function
  | `Null -> Ok Home_box.Empty
  | `String "unknown" -> Ok Home_box.Unknown
  | `Assoc fields
    when List.mem place.box source_boxes && Field.has "violet_blocked" fields ->
      read_source_audit place fields
  | json ->
      Result.map
        (fun pokemon -> Home_box.Occupied pokemon)
        (read_pokemon place json)

let read_box ~source_boxes fields box =
  let capacity = Home_box.capacity in
  match Field.find (string_of_int box) fields with
  | None -> Ok (box, [])
  | Some (`List slots) when List.length slots = capacity ->
      let read i json =
        read_slot ~source_boxes { Home_box.box; slot = i + 1 } json
      in
      let* slots = Field.mapi_list read slots in
      Ok (box, slots)
  | Some _ ->
      Error (Printf.sprintf "HOME box %d: expected %d slots" box capacity)

let inventory ~source_boxes ~boxes json =
  let* fields = Field.as_object "HOME inventory" json in
  let* read = Field.map_list (read_box ~source_boxes fields) boxes in
  Ok (Home_box.observed read)
