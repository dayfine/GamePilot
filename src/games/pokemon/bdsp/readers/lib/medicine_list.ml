module PB = Switch.Picture_box

let rows = 7
let frame_width = 1920.
let frame_height = 1080.
let row_pitch = 81

(* A box in pixels of the 1920x1080 frame, as a probe box. *)
let box ~x ~y ~w ~h : Wire.box =
  {
    x = float_of_int x /. frame_width;
    y = float_of_int y /. frame_height;
    w = float_of_int w /. frame_width;
    h = float_of_int h /. frame_height;
  }

(* A box of row k, [y] its top on row 0, in frame pixels. *)
type row_box = { x : int; y : int; w : int; h : int }

let row_box (b : row_box) k =
  box ~x:b.x ~y:(b.y + (row_pitch * k)) ~w:b.w ~h:b.h

(* Row k's outline strip, across the highlight's left edge. *)
let outline_strip = { x = 824; y = 240; w = 20; h = 36 }

(* Row k's icon window, around its 38x48 icon with 14 pixels each side. *)
let icon_window = { x = 858; y = 218; w = 66; h = 76 }
let outline_box = row_box outline_strip
let icon_box = row_box icon_window

(* The outline: red (224, 99, 96) or grey (144, 141, 134); the list's cream
   has green and blue over 220. *)
let outline_max = 170
let channel_max = 255
let outline_min_share = 0.15
let other_max_share = 0.05

(* On test/images/medicine/ through the daemon's probe_images: on the 1080p
   captures a medicine's own row 0.0013 at most (0.0055 shifted as another
   capture card might show it, regen_fixture.sh), every other row 0.0455 at
   least (0.0402 shifted); on scaled-up JPEG run frames 0.0172 and 0.0296. *)
let icon_max_score = 0.020

let icon_assets =
  [
    ( "Full Restore",
      "src/games/pokemon/bdsp/assets/medicine-icon-full-restore.png" );
    ("Max Potion", "src/games/pokemon/bdsp/assets/medicine-icon-max-potion.png");
  ]

let icon_asset name = List.assoc_opt name icon_assets
let outline_id k = Printf.sprintf "bdsp_medicine_outline_%d" k

let icon_id name k =
  let slug =
    String.map
      (fun c -> if c = ' ' then '_' else c)
      (String.lowercase_ascii name)
  in
  Printf.sprintf "bdsp_medicine_icon_%s_%d" slug k

let all_rows = List.init rows Fun.id

let outline_probe ~picture k =
  Option.map
    (fun box ->
      Wire.color_count_probe ~id:(outline_id k) ~box ~delivery:Every
        ~min:(0, 0, 0)
        ~max:(channel_max, outline_max, outline_max))
    (PB.clipped ~picture (outline_box k))

let icon_probe ~picture (name, template) k =
  Option.map
    (fun box ->
      Wire.template_match_probe ~id:(icon_id name k) ~box ~delivery:Every
        ~template ())
    (PB.whole ~picture (icon_box k))

let probes ~picture ~icons =
  List.filter_map (outline_probe ~picture) all_rows
  @ List.concat_map
      (fun icon -> List.filter_map (icon_probe ~picture icon) all_rows)
      icons

type view = { cursor : int; item : int option }

let share m k = Switch.Color_share.read m (outline_id k)

let score m name k =
  match Effects.probe m (icon_id name k) with
  | Some (Wire.Template_match { score; _ }) -> Some score
  | _ -> None

let outlined m k =
  Option.fold ~none:false ~some:(fun s -> s >= outline_min_share) (share m k)

let plain m k =
  Option.fold ~none:false ~some:(fun s -> s <= other_max_share) (share m k)

let cursor m =
  match List.filter (outlined m) all_rows with
  | [ k ] when List.for_all (fun j -> j = k || plain m j) all_rows -> Some k
  | _ -> None

(* The best row under the limit. *)
let item m name =
  let best acc k =
    match (score m name k, acc) with
    | Some s, None when s <= icon_max_score -> Some (k, s)
    | Some s, Some (_, b) when s < b -> Some (k, s)
    | _ -> acc
  in
  Option.map fst (List.fold_left best None all_rows)

let read m name =
  Option.map (fun cursor -> { cursor; item = item m name }) (cursor m)

let text f = function None -> "-" | Some v -> f v

let describe m name =
  let shares =
    List.map (fun k -> text (Printf.sprintf "%.2f") (share m k)) all_rows
  in
  let scores =
    List.map (fun k -> text (Printf.sprintf "%.4f") (score m name k)) all_rows
  in
  Printf.sprintf "outline %s; %s icon %s" (String.concat " " shares) name
    (String.concat " " scores)
