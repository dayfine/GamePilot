open Home_dex_plan
module Field = Json_field

let ( let* ) = Result.bind
let unread = "-"

let outcome_names =
  List.map (fun o -> (o, Slot_audit.outcome_name o)) Slot_audit.outcomes

let header =
  [ "national_dex"; "box"; "slot" ]
  @ List.map Slot_audit.game_name Slot_audit.games

let cell audit place game =
  match Slot_audit.outcome audit game place with
  | Some outcome -> Slot_audit.outcome_name outcome
  | None -> unread

let row audit (place : Home_box.place) =
  let national =
    Option.fold ~none:unread ~some:string_of_int (Living_index.national place)
  in
  [ national; string_of_int place.box; string_of_int place.slot ]
  @ List.map (cell audit place) Slot_audit.games

let rows audit = List.map (row audit) (Slot_audit.places audit)

let to_tsv audit =
  String.concat "\n" (List.map (String.concat "\t") (header :: rows audit))
  ^ "\n"

let read_cell ~where place audit (game, text) =
  let* audit = audit in
  if text = unread then Ok audit
  else
    match List.find_opt (fun (_, name) -> name = text) outcome_names with
    | Some (outcome, _) ->
        Ok (Slot_audit.fold audit game [ { place; outcome } ])
    | None -> Error (where ^ "unknown outcome " ^ text)

let read_cells ~where audit box slot cells =
  match (int_of_string_opt box, int_of_string_opt slot) with
  | Some box, Some slot ->
      List.fold_left
        (read_cell ~where { Home_box.box; slot })
        (Ok audit)
        (List.combine Slot_audit.games cells)
  | _ -> Error (where ^ "box and slot must be numbers")

let read_row audit (number, line) =
  let* audit = audit in
  let where = Printf.sprintf "audit line %d: " number in
  match String.split_on_char '\t' line with
  | _national :: box :: slot :: cells
    when List.length cells = List.length Slot_audit.games ->
      read_cells ~where audit box slot cells
  | _ -> Error (where ^ "expected the columns " ^ String.concat ", " header)

let of_tsv text =
  let numbered = List.mapi (fun i line -> (i + 1, line)) in
  match numbered (String.split_on_char '\n' text) with
  | (_, first) :: rest when String.split_on_char '\t' first = header ->
      List.fold_left read_row (Ok Slot_audit.empty)
        (List.filter (fun (_, line) -> String.trim line <> "") rest)
  | _ ->
      Error ("audit line 1: expected the columns " ^ String.concat ", " header)

let slots ~where key fields =
  let slot = function
    | `Int n when 1 <= n && n <= Home_box.capacity -> Ok n
    | _ -> Error (Printf.sprintf "%s%s: expected slots 1 to 30" where key)
  in
  let* items = Field.list_opt ~where key fields in
  Field.map_list slot (Option.value ~default:[] items)

let read_box ~where fields =
  let* box = Field.int ~where "box" fields in
  let listed (outcome, key) =
    let* slots = slots ~where key fields in
    Ok
      (List.map
         (fun slot -> { Slot_audit.place = { box; slot }; outcome })
         slots)
  in
  let* seen = Field.map_list listed outcome_names in
  let seen = List.concat seen in
  let places = List.map (fun (o : Slot_audit.observation) -> o.place) seen in
  if List.length (List.sort_uniq compare places) = List.length places then
    Ok seen
  else Error (where ^ "a slot is listed under two outcomes")

let observations json =
  let where = "observations." in
  let* fields = Field.as_object where json in
  let* name = Field.string ~where "game" fields in
  let* game = Slot_audit.game_of_name name in
  let* boxes = Field.records ~where "boxes" fields read_box in
  Ok (game, List.concat boxes)

let observations_json game (boxes : Pokemon_home.Box_observation.t list) :
    Yojson.Safe.t =
  let slots outcome numbers =
    (Slot_audit.outcome_name outcome, `List (List.map (fun n -> `Int n) numbers))
  in
  let box (seen : Pokemon_home.Box_observation.t) =
    `Assoc
      [
        ("box", `Int seen.home_box);
        slots Moved seen.moved;
        slots Marked seen.marked;
        slots Refused seen.refused;
        slots Empty seen.empty;
      ]
  in
  `Assoc
    [
      ("game", `String (Slot_audit.game_name game));
      ("boxes", `List (List.map box boxes));
    ]

let log_prefix = "home-sync-observations: "

let log_lines game boxes =
  List.map
    (fun box ->
      log_prefix ^ Yojson.Safe.to_string (observations_json game [ box ]))
    boxes

(* What follows [log_prefix] in the line, wherever it starts. *)
let logged line =
  let n = String.length log_prefix in
  let rec from i =
    if i + n > String.length line then None
    else if String.sub line i n = log_prefix then
      Some (String.sub line (i + n) (String.length line - i - n))
    else from (i + 1)
  in
  from 0

let of_string text = Result.bind (Repo_io.Json_file.of_string text) observations

let observations_of_text text =
  match List.filter_map logged (String.split_on_char '\n' text) with
  | [] -> of_string text
  | lines -> (
      let* seen = Field.map_list of_string lines in
      match seen with
      | (game, _) :: _ when List.for_all (fun (g, _) -> g = game) seen ->
          Ok (game, List.concat_map snd seen)
      | _ -> Error "the log's observations name more than one game")
