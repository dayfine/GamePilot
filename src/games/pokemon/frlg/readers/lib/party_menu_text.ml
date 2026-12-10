type box = { width : int; height : int; pixels : string }
type t = box list

let slots = 6
let row_step = 24
let pixel_tolerance = 25
let max_differing_pixels = 0

(* Game pixels: slot 1's name, level and HP numbers in the big box... *)
let lead_boxes : (string * Wire.box) list =
  [
    ("name", { x = 30.; y = 38.; w = 52.; h = 9. });
    ("level", { x = 36.; y = 47.; w = 34.; h = 9. });
    ("hp", { x = 44.; y = 63.; w = 40.; h = 9. });
  ]

(* ...and slot 2's row: its name from right of its icon, its level up to the
   gender mark, its HP numbers under the bar. Later rows are lower. *)
let row_boxes : (string * Wire.box) list =
  [
    ("name", { x = 119.; y = 14.; w = 50.; h = 8. });
    ("level", { x = 126.; y = 23.; w = 32.; h = 8. });
    ("hp", { x = 198.; y = 23.; w = 40.; h = 8. });
  ]

let slot_boxes slot =
  if slot = 1 then lead_boxes
  else
    let dy = float_of_int (row_step * (slot - 2)) in
    List.map
      (fun (part, (box : Wire.box)) -> (part, { box with y = box.y +. dy }))
      row_boxes

let all_slots = List.init slots (fun i -> i + 1)

let ids =
  List.concat_map
    (fun slot ->
      List.map
        (fun (part, box) -> (Printf.sprintf "party.text.%d.%s" slot part, box))
        (slot_boxes slot))
    all_slots

let probes =
  List.map
    (fun (id, box) ->
      Wire.gray_pixels_probe ~id ~box:(Game_pixels.box box) ~delivery:Every)
    ids

let box_of m id =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      Some { width; height; pixels }
  | _ -> None

let all_boxes m =
  let boxes = List.filter_map (fun (id, _) -> box_of m id) ids in
  if List.length boxes = List.length ids then Some boxes else None

let read m =
  if Party_menu.layout m = Some Party_menu.Single then all_boxes m else None

let median b =
  let values =
    List.sort compare
      (List.init (String.length b.pixels) (fun i -> Char.code b.pixels.[i]))
  in
  match List.nth_opt values (List.length values / 2) with
  | Some v -> v
  | None -> 0

let same_size a b =
  a.width = b.width && a.height = b.height
  && String.length a.pixels = String.length b.pixels

(* Each pixel's move against its box's plate, so the capture's brightness
   drops out; [None] for boxes of another size. *)
let moves a b =
  if not (same_size a b) then None
  else
    let ma = median a and mb = median b in
    Some
      (List.init (String.length a.pixels) (fun i ->
           abs (Char.code a.pixels.[i] - ma - (Char.code b.pixels.[i] - mb))))

let box_differing a b =
  match moves a b with
  | Some ms -> List.length (List.filter (fun m -> m > pixel_tolerance) ms)
  | None -> max (String.length a.pixels) (String.length b.pixels)

let gray_levels = 255

let box_largest a b =
  match moves a b with
  | Some ms -> List.fold_left max 0 ms
  | None -> gray_levels

let per_box a b =
  if List.length a <> List.length b then None
  else Some (List.map2 box_differing a b)

let differing_pixels a b =
  match per_box a b with
  | Some counts -> List.fold_left ( + ) 0 counts
  | None -> max_int

let largest_move a b =
  if List.length a <> List.length b then gray_levels
  else List.fold_left max 0 (List.map2 box_largest a b)

let boxes_per_slot = 3
let slot_of_box i = (i / boxes_per_slot) + 1

let differing_slots a b =
  match per_box a b with
  | None -> all_slots
  | Some counts ->
      List.mapi (fun i c -> if c > 0 then Some (slot_of_box i) else None) counts
      |> List.filter_map Fun.id |> List.sort_uniq compare

let same a b = differing_pixels a b <= max_differing_pixels

let box_json b =
  `Assoc
    [
      ("width", `Int b.width);
      ("height", `Int b.height);
      ("pixels", `String (Wire.Base64.encode b.pixels));
    ]

let to_json t = `List (List.map box_json t)

let box_of_json where json =
  let open Json_field in
  let* o = as_object where json in
  let* width = int ~where "width" o in
  let* height = int ~where "height" o in
  let* text = string ~where "pixels" o in
  match Wire.Base64.decode text with
  | Some pixels when String.length pixels = width * height ->
      Ok { width; height; pixels }
  | _ -> Error (where ^ "pixels are not width * height base64 bytes.")

let of_json ~where = function
  | `List boxes when List.length boxes = List.length ids ->
      Json_field.mapi_list
        (fun i json -> box_of_json (Json_field.item_where where "boxes" i) json)
        boxes
  | _ ->
      Error
        (Printf.sprintf "%sexpected a list of %d boxes." where (List.length ids))
