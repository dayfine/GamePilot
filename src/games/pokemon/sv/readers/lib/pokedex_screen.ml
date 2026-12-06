type counts = { caught : int option; battled : int option }
type book = { counts : counts; title_ink : float; rewards_waiting : bool }

type t =
  | Not_shown
  | Home of { counts : counts; books : int }
  | Book of book
  | Rewards of { rewards_waiting : bool }

let header_id = "sv.dex.header"
let bar_id = "sv.dex.book_bar"
let panel_id = "sv.dex.rewards_panel"
let book_dot_id = "sv.dex.book_dot"
let panel_dot_id = "sv.dex.panel_dot"
let title_id = "sv.dex.title"
let book_caught_id = "sv.dex.book_caught"
let book_battled_id = "sv.dex.book_battled"

type shelf = { books : int; shift : int }

(* Three books first: on a two-book home their pill box is wood (red 180 up),
   while on a three-book home the two-book pill box is the pill's corner over
   wood, its stddevs summing to 46, just past the limit. *)
let shelves = [ { books = 3; shift = 224 }; { books = 2; shift = 0 } ]
let shelf_id shelf part = Printf.sprintf "sv.dex.home%d.%s" shelf.books part
let pill_id shelf = shelf_id shelf "pill"
let home_caught_id shelf = shelf_id shelf "caught"
let home_battled_id shelf = shelf_id shelf "battled"
let pill_box : Switch.Native_box.t = { x = 1180; y = 345; w = 30; h = 10 }
let header_box : Switch.Native_box.t = { x = 700; y = 125; w = 200; h = 15 }
let bar_box : Switch.Native_box.t = { x = 640; y = 225; w = 160; h = 25 }
let panel_box : Switch.Native_box.t = { x = 700; y = 480; w = 300; h = 40 }
let book_dot_box : Switch.Native_box.t = { x = 271; y = 813; w = 16; h = 16 }
let panel_dot_box : Switch.Native_box.t = { x = 271; y = 343; w = 16; h = 16 }
let title_box : Switch.Native_box.t = { x = 760; y = 225; w = 410; h = 33 }

let home_caught_box : Switch.Native_box.t =
  { x = 1185; y = 352; w = 102; h = 38 }

let home_battled_box : Switch.Native_box.t =
  { x = 1185; y = 422; w = 102; h = 38 }

let book_caught_box : Switch.Native_box.t = { x = 312; y = 222; w = 98; h = 38 }

let book_battled_box : Switch.Native_box.t =
  { x = 492; y = 222; w = 108; h = 38 }

let channel_max = 255

let red : Wire.color_range =
  let red_lo = 190 and green_blue_hi = 120 in
  { min = (red_lo, 0, 0); max = (channel_max, green_blue_hi, green_blue_hi) }

let white : Wire.color_range =
  let lo = 190 in
  { min = (lo, lo, lo); max = (channel_max, channel_max, channel_max) }

let count_probe ~picture id area (range : Wire.color_range) =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.color_count_probe ~id ~box ~delivery:Every ~min:range.min
           ~max:range.max)
       (Switch.Native_box.probe_box ~picture area))

let shelf_probes ~picture shelf =
  let at box = Switch.Native_box.shifted ~dx:shelf.shift box in
  List.concat
    [
      Switch.Box_color.probe ~picture ~id:(pill_id shelf) (at pill_box);
      Digit_shapes.probe ~picture ~id:(home_caught_id shelf)
        (at home_caught_box);
      Digit_shapes.probe ~picture ~id:(home_battled_id shelf)
        (at home_battled_box);
    ]

let probes ~picture =
  List.concat
    [
      Switch.Box_color.probe ~picture ~id:header_id header_box;
      Switch.Box_color.probe ~picture ~id:bar_id bar_box;
      Switch.Box_color.probe ~picture ~id:panel_id panel_box;
      count_probe ~picture book_dot_id book_dot_box red;
      count_probe ~picture panel_dot_id panel_dot_box red;
      count_probe ~picture title_id title_box white;
      Digit_shapes.probe ~picture ~id:book_caught_id book_caught_box;
      Digit_shapes.probe ~picture ~id:book_battled_id book_battled_box;
    ]
  @ List.concat_map (shelf_probes ~picture) shelves

type colour_limits = {
  header_min : float;
  header_spread : float;
  navy_red_max : float;
  navy_green_lo : float;
  navy_green_hi : float;
  navy_blue_lo : float;
  navy_blue_hi : float;
  navy_spread : float;
  pill_red_lo : float;
  pill_red_hi : float;
  pill_green_lo : float;
  pill_green_hi : float;
  pill_blue_lo : float;
  pill_blue_hi : float;
  pill_spread : float;
  dot_share : float;
  same_title : float;
}

let limits =
  {
    header_min = 205.;
    header_spread = 20.;
    navy_red_max = 50.;
    navy_green_lo = 35.;
    navy_green_hi = 65.;
    navy_blue_lo = 52.;
    navy_blue_hi = 85.;
    navy_spread = 12.;
    pill_red_lo = 90.;
    pill_red_hi = 145.;
    pill_green_lo = 70.;
    pill_green_hi = 120.;
    pill_blue_lo = 58.;
    pill_blue_hi = 100.;
    pill_spread = 45.;
    dot_share = 0.35;
    same_title = 0.01;
  }

let header (s : Switch.Solid_color.stats) =
  Float.min s.mean.r (Float.min s.mean.g s.mean.b) >= limits.header_min
  && Switch.Solid_color.sum s.stddev <= limits.header_spread

let navy (s : Switch.Solid_color.stats) =
  s.mean.r <= limits.navy_red_max
  && s.mean.g >= limits.navy_green_lo
  && s.mean.g <= limits.navy_green_hi
  && s.mean.b >= limits.navy_blue_lo
  && s.mean.b <= limits.navy_blue_hi
  && Switch.Solid_color.sum s.stddev <= limits.navy_spread

let pill (s : Switch.Solid_color.stats) =
  s.mean.r >= limits.pill_red_lo
  && s.mean.r <= limits.pill_red_hi
  && s.mean.g >= limits.pill_green_lo
  && s.mean.g <= limits.pill_green_hi
  && s.mean.b >= limits.pill_blue_lo
  && s.mean.b <= limits.pill_blue_hi
  && Switch.Solid_color.sum s.stddev <= limits.pill_spread

let holds m id test =
  match Switch.Solid_color.stats m id with Some s -> test s | None -> false

let dot m id =
  match Switch.Color_share.read m id with
  | Some share -> share >= limits.dot_share
  | None -> false

let counts m ~caught ~battled =
  { caught = Digit_shapes.read m caught; battled = Digit_shapes.read m battled }

let book m =
  {
    counts = counts m ~caught:book_caught_id ~battled:book_battled_id;
    title_ink = Option.value ~default:0. (Switch.Color_share.read m title_id);
    rewards_waiting = dot m book_dot_id;
  }

let shelf_home m shelf =
  let caught = home_caught_id shelf and battled = home_battled_id shelf in
  Home { counts = counts m ~caught ~battled; books = shelf.books }

let home m =
  match List.find_opt (fun shelf -> holds m (pill_id shelf) pill) shelves with
  | Some shelf -> shelf_home m shelf
  | None -> Not_shown

let read m =
  if not (holds m header_id header) then Not_shown
  else if holds m bar_id navy then Book (book m)
  else if holds m panel_id navy then
    Rewards { rewards_waiting = dot m panel_dot_id }
  else home m

let same_book a b =
  a.counts = b.counts
  && Float.abs (a.title_ink -. b.title_ink) <= limits.same_title

let count_to_string = function Some n -> string_of_int n | None -> "?"

let counts_to_string c =
  Printf.sprintf "%s caught, %s battled" (count_to_string c.caught)
    (count_to_string c.battled)
