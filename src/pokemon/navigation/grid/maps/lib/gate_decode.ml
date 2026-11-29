open Json_field
open Grid_field
open Map_gates

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a record with two bad fields reports the
   same one. *)

let open_glyphs = ".~2468"

let openers =
  [
    ("card_key_face_a", Card_key);
    ("quiz_answer", Quiz_answer);
    ("cut", Cut);
    ("rock_smash", Rock_smash);
  ]

let tile_list ~where key obj =
  let* tiles = list_opt ~where key obj in
  match tiles with
  | Some (_ :: _ as tiles) ->
      mapi_list
        (fun i tile -> pair (Printf.sprintf "%s%s[%d]" where key i) tile)
        tiles
  | _ -> error "%s%s is not a non-empty list of [x, y]." where key

let open_tile ~where obj =
  let* glyph = string ~where "open_glyph" obj in
  let tile =
    if String.length glyph = 1 && String.contains open_glyphs glyph.[0] then
      Tile_kind.of_glyph glyph.[0]
    else None
  in
  match tile with
  | Some tile -> Ok tile
  | None ->
      error "%sopen_glyph \"%s\" is not one of %s." where glyph open_glyphs

let open_at_new_game ~where obj =
  let* text = string ~where "new_game" obj in
  match text with
  | "open" -> Ok true
  | "closed" -> Ok false
  | text -> error "%snew_game \"%s\" is not open or closed." where text

let on_off ~where key obj =
  let* text = string ~where key obj in
  match text with
  | "on" -> Ok true
  | "off" -> Ok false
  | text -> error "%s%s \"%s\" is not on or off." where key text

let flag_control ~where obj =
  let* name = string ~where "opens_by" obj in
  match List.assoc_opt name openers with
  | Some opener ->
      let+ flag = string ~where "flag" obj in
      Flag { opener; flag }
  | None ->
      error
        "%sopens_by \"%s\" is not card_key_face_a, quiz_answer, cut or \
         rock_smash."
        where name

let switch_control ~where obj =
  let* open_when_on = on_off ~where "open_when" obj in
  let+ switch_id = string ~where "switch" obj in
  Switch { switch_id; open_when_on }

let control ~where obj =
  let by_flag = has "opens_by" obj || has "flag" obj in
  let by_switch = has "switch" obj || has "open_when" obj in
  match (by_flag, by_switch) with
  | true, false -> flag_control ~where obj
  | false, true -> switch_control ~where obj
  | _ ->
      error "%sneeds opens_by and flag, or switch and open_when, and not both."
        where

(* A flag gate starts closed; a switch gate starts as the switch is off. *)
let check_new_game ~where gate =
  let expected =
    match gate.control with
    | Flag _ -> false
    | Switch { open_when_on; _ } -> not open_when_on
  in
  if gate.open_at_new_game <> expected then
    error "%snew_game is %s, but the gate starts %s." where
      (if gate.open_at_new_game then "open" else "closed")
      (if expected then "open" else "closed")
  else Ok ()

let gate ~where (gate_id, value) =
  let where = Printf.sprintf "%sgates.%s" where gate_id in
  let* obj = as_object where value in
  let where = where ^ "." in
  let* control = control ~where obj in
  let* open_at_new_game = open_at_new_game ~where obj in
  let* open_tile = open_tile ~where obj in
  let* gate_tiles = tile_list ~where "tiles" obj in
  let gate = { gate_id; gate_tiles; open_tile; open_at_new_game; control } in
  let+ () = check_new_game ~where gate in
  gate

let gates ~where obj =
  let* gates = entries ~where "gates" obj in
  map_list (gate ~where) gates

let pair_field ~where key obj =
  let* value = field ~where key obj in
  pair (where ^ key) value

let statue ~where obj =
  let* facing = direction ~where "facing" obj in
  let* face_from = pair_field ~where "face_from" obj in
  let+ statue_tile = pair_field ~where "coord" obj in
  { statue_tile; face_from; facing }

let non_empty ~where key = function
  | [] -> error "%s%s is missing or empty." where key
  | items -> Ok items

let non_empty_records ~where key obj read =
  let* items = records ~where key obj read in
  non_empty ~where key items

let press ~where obj =
  let* toggle = bool_or ~where ~default:true "toggle" obj in
  if toggle then
    let+ statues = non_empty_records ~where "statues" obj statue in
    Statues statues
  else
    let button ~where obj = pair_field ~where "coord" obj in
    let* set_value = int ~where "set_value" obj in
    let+ buttons = non_empty_records ~where "buttons" obj button in
    Boulder_buttons { buttons; set_value }

let floors ~where obj =
  match find "floors" obj with
  | Some (`List (_ :: _) as names) -> strings (where ^ "floors") names
  | _ -> error "%sfloors is not a non-empty list of map names." where

let switch ~where (switch_name, value) =
  let where = Printf.sprintf "%sswitches.%s" where switch_name in
  let* obj = as_object where value in
  let where = where ^ "." in
  let* press = press ~where obj in
  let* floors = floors ~where obj in
  let+ switch_flag = string ~where "flag" obj in
  { switch_name; switch_flag; floors; press }

let switches ~where obj =
  let* switches = entries ~where "switches" obj in
  map_list (switch ~where) switches
