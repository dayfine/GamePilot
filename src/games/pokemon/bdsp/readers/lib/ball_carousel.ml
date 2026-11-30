module PB = Switch.Picture_box

let frame_width = 1920.
let frame_height = 1080.

(* A box in pixels of the 1920x1080 frame, as a probe box. *)
let box ~x ~y ~w ~h : Wire.box =
  {
    x = float_of_int x /. frame_width;
    y = float_of_int y /. frame_height;
    w = float_of_int w /. frame_width;
    h = float_of_int h /. frame_height;
  }

(* A box in frame pixels. *)
type pixels = { x : int; y : int; w : int; h : int }

let of_pixels (p : pixels) = box ~x:p.x ~y:p.y ~w:p.w ~h:p.h

(* The name box's white left of the icon, (246, 247, 247) on every capture. *)
let name_strip = of_pixels { x = 1180; y = 706; w = 8; h = 56 }
let white_min = 215
let channel_max = 255

(* The count box's blue-grey left of its number, (118, 143, 166). *)
let count_strip = of_pixels { x = 1680; y = 706; w = 20; h = 56 }

(* Each channel within 32 of the measured colour. *)
let count_red = 118
let count_green = 143
let count_blue = 166
let count_margin = 32
let strip_min_share = 0.90

(* The icon's 46x46 at (1192, 711), and 14 pixels round its 32x32 middle. *)
let icon_window = of_pixels { x = 1185; y = 704; w = 60; h = 60 }

(* On test/images/balls/ through the daemon's probe_images: the shown ball's
   own template 0.0000 (it was cut from that capture; 0.0071 at most shifted as
   another capture card might show it, regen_fixture.sh), every other template
   0.0416 at least (0.0360 shifted; the nearest Ultra on Nest, Dive on
   Premier). *)
let icon_max_score = 0.015

let asset slug =
  Printf.sprintf "src/games/pokemon/bdsp/assets/ball-icon-%s.png" slug

let slugs =
  [
    ("Poké Ball", "poke");
    ("Premier Ball", "premier");
    ("Great Ball", "great");
    ("Dusk Ball", "dusk");
    ("Quick Ball", "quick");
    ("Dive Ball", "dive");
    ("Nest Ball", "nest");
    ("Net Ball", "net");
    ("Ultra Ball", "ultra");
    ("Luxury Ball", "luxury");
  ]

let icon_assets = List.map (fun (name, slug) -> (name, asset slug)) slugs
let icon_asset name = List.assoc_opt name icon_assets

(* A ball with no template keeps its name's letters and digits. *)
let slug name =
  match List.assoc_opt name slugs with
  | Some s -> s
  | None ->
      String.map
        (fun c -> match c with 'a' .. 'z' | '0' .. '9' -> c | _ -> '_')
        (String.lowercase_ascii name)

let name_id = "bdsp_ball_name_box"
let count_id = "bdsp_ball_count_box"
let icon_id name = "bdsp_ball_icon_" ^ slug name

let strip_probe ~picture ~id (min, max) strip =
  Option.map
    (fun box -> Wire.color_count_probe ~id ~box ~delivery:Every ~min ~max)
    (PB.clipped ~picture strip)

let icon_probe ~picture (name, template) =
  Option.map
    (fun box ->
      Wire.template_match_probe ~id:(icon_id name) ~box ~delivery:Every
        ~template ())
    (PB.whole ~picture icon_window)

let white =
  ((white_min, white_min, white_min), (channel_max, channel_max, channel_max))

let blue_grey =
  let m = count_margin in
  ( (count_red - m, count_green - m, count_blue - m),
    (count_red + m, count_green + m, count_blue + m) )

let probes ~picture ~icons =
  List.filter_map Fun.id
    [
      strip_probe ~picture ~id:name_id white name_strip;
      strip_probe ~picture ~id:count_id blue_grey count_strip;
    ]
  @ List.filter_map (icon_probe ~picture) icons

type view = Ball of string | Unknown_ball

let share m id = Switch.Color_share.read m id

let score m name =
  match Effects.probe m (icon_id name) with
  | Some (Wire.Template_match { score; _ }) -> Some score
  | _ -> None

let held m id =
  Option.fold ~none:false ~some:(fun s -> s >= strip_min_share) (share m id)

(* The best ball under the limit. *)
let best m names =
  let better acc name =
    match (score m name, acc) with
    | Some s, None when s <= icon_max_score -> Some (name, s)
    | Some s, Some (_, b) when s < b -> Some (name, s)
    | _ -> acc
  in
  List.fold_left better None names

let read m names =
  if held m name_id && held m count_id then
    Some
      (match best m names with
      | Some (name, _) -> Ball name
      | None -> Unknown_ball)
  else None

let text f = function None -> "-" | Some v -> f v

let describe m names =
  let scores =
    List.map
      (fun name ->
        Printf.sprintf "%s %s" (slug name)
          (text (Printf.sprintf "%.4f") (score m name)))
      names
  in
  Printf.sprintf "name box %s, count box %s; icons %s"
    (text (Printf.sprintf "%.2f") (share m name_id))
    (text (Printf.sprintf "%.2f") (share m count_id))
    (String.concat ", " scores)
