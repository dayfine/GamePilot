open Json_field

type t = { national_dex : int; box : int; slot : int; icon : string }

let last_national_dex = 1025
let first_living_box = Home_dex_plan.Dex_layout.first_living_box

(* The living dex fills every other box, 30 species each: box 21 holds 1-30,
   box 23 holds 31-60. *)
let per_box = Box_view.columns * Box_view.slot_rows

let living_dex_species ~box ~slot =
  let past_first = box - first_living_box in
  let n = (per_box * (past_first / 2)) + slot in
  if past_first >= 0 && past_first mod 2 = 0 && n <= last_national_dex then
    Some n
  else None

let slot_number (s : Box_view.slot) = (s.row * Box_view.columns) + s.col + 1

let slot_of_number n : Box_view.slot =
  {
    pane = Home_box;
    row = (n - 1) / Box_view.columns;
    col = (n - 1) mod Box_view.columns;
  }

let harvest ~box ~species m =
  List.filter_map
    (fun s ->
      let slot = slot_number s in
      match (species slot, Box_icon.window m s) with
      | Some national_dex, Some window when not (Box_view.empty m s) ->
          Some { national_dex; box; slot; icon = Box_icon.icon window }
      | _ -> None)
    (Box_view.all_slots Home_box)

let to_json t : Yojson.Safe.t =
  `Assoc
    [
      ("national_dex", `Int t.national_dex);
      ("box", `Int t.box);
      ("slot", `Int t.slot);
      ("width", `Int Box_icon.width);
      ("height", `Int Box_icon.height);
      ("icon", `String (Wire.Base64.encode t.icon));
    ]

let of_json json =
  let where = "icon template: " in
  let* o = as_object "icon template" json in
  let* national_dex = int ~where "national_dex" o in
  let* box = int ~where "box" o in
  let* slot = int ~where "slot" o in
  let* w = int ~where "width" o in
  let* h = int ~where "height" o in
  let* text = string ~where "icon" o in
  match Wire.Base64.decode text with
  | Some icon
    when w = Box_icon.width && h = Box_icon.height && String.length icon = w * h
    ->
      Ok { national_dex; box; slot; icon }
  | Some _ | None ->
      error "%sicon is not %dx%d base64 gray bytes." where Box_icon.width
        Box_icon.height

let to_lines ts =
  String.concat ""
    (List.map (fun t -> Yojson.Safe.to_string (to_json t) ^ "\n") ts)

let parse_line line = Result.bind (Repo_io.Json_file.of_string line) of_json

let of_lines text =
  String.split_on_char '\n' text
  |> List.mapi (fun i line -> (i + 1, String.trim line))
  |> List.filter (fun (_, line) -> line <> "")
  |> map_list (fun (n, line) ->
         Result.map_error
           (fun e -> Printf.sprintf "line %d: %s" n e)
           (parse_line line))
