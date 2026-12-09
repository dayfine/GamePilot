module F = Frame_box

(* The icon's box over HOME's first slot, in 1920x1080 frame pixels: centred
   at [first_x], from [above] rows over [first_y] (the slot's centre,
   {!Box_view}'s glow and icon drop) to [below] rows under it; the other slots
   [col_pitch] and [row_pitch] apart. HOME's badges over a slot reach down to
   about 17 rows above its centre, so the window's top ([above] + [bob]) stays
   under them. *)
type icon_geom = {
  first_x : int;
  first_y : int;
  col_pitch : int;
  row_pitch : int;
  half_width : int;
  above : int;
  below : int;
  bob : int;
}

let g =
  {
    first_x = 144;
    first_y = 256;
    col_pitch = 138;
    row_pitch = 112;
    half_width = 36;
    above = 7;
    below = 40;
    bob = 10;
  }

let width = 2 * g.half_width
let height = g.above + g.below
let bob = g.bob
let window_height = height + (2 * g.bob)
let probe_id (s : Box_view.slot) = Printf.sprintf "home.icon.%d.%d" s.row s.col

let window_box (s : Box_view.slot) : F.t =
  {
    x = g.first_x + (g.col_pitch * s.col) - g.half_width;
    y = g.first_y + (g.row_pitch * s.row) - g.above - g.bob;
    w = width;
    h = window_height;
  }

let probes () =
  List.map
    (fun s ->
      Wire.gray_pixels_probe ~id:(probe_id s)
        ~box:(F.box (window_box s))
        ~delivery:Every)
    (Box_view.all_slots Home_box)

let window m (s : Box_view.slot) =
  match (s.pane, Effects.probe m (probe_id s)) with
  | Home_box, Some (Wire.Gray_pixels { width = w; height = h; pixels })
    when w = width && h = window_height && String.length pixels = w * h ->
      Some pixels
  | (Home_box | Game_box), _ -> None

let icon window = String.sub window (g.bob * width) (height * width)
