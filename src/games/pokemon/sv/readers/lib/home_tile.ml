type game = Scarlet | Violet

let slug = function Scarlet -> "scarlet" | Violet -> "violet"

let art_template g =
  Printf.sprintf "src/games/pokemon/sv/assets/new-game/switch-home-art-%s.png"
    (slug g)

let art_id g k = Printf.sprintf "sv.home_art_%s%d" (slug g) k

(* The templates were cut 330x140 from y 320 of a 1920x1080 frame, 2 pixels in
   from the tile's left edge: the art above the logo. The box gives them about
   20 pixels on every side. *)
let frame_w = 1920.
let frame_h = 1080.
let box_margin_x = 20.
let box_w = 370.
let box_y = 300.
let box_h = 180.

let art_box k : Wire.box =
  {
    x = Switch.Home_screen.tile_x k -. (box_margin_x /. frame_w);
    y = box_y /. frame_h;
    w = box_w /. frame_w;
    h = box_h /. frame_h;
  }

let probes g ~art =
  List.init Switch.Home_screen.tiles (fun k ->
      Wire.template_ncc_probe ~id:(art_id g k) ~box:(art_box k) ~delivery:Every
        ~template:art ())

let min_score = 0.8

let score m id =
  match Effects.probe m id with
  | Some (Wire.Template_ncc { score; _ }) -> Some score
  | _ -> None

let on_tile g m =
  match Switch.Home_screen.cursor m with
  | None -> false
  | Some k ->
      Option.fold ~none:false
        ~some:(fun s -> s >= min_score)
        (score m (art_id g k))

let channel_max = 255
let green_hi = 100

let tile_color : game -> Switch.Home_screen.tile_color = function
  | Scarlet ->
      let red_lo = 150 and blue_hi = 120 in
      { min = (red_lo, 0, 0); max = (channel_max, green_hi, blue_hi) }
  | Violet ->
      let red_lo = 80 and red_hi = 200 and blue_lo = 150 in
      { min = (red_lo, 0, blue_lo); max = (red_hi, green_hi, channel_max) }
