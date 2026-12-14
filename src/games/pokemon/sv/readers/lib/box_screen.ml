(* Not the fork's arrow search (PokemonSV_BoxDetection.cpp): colours only,
   its slot bodies and empty test kept. Cards and 120 px slots both from y
   200, 126 px apart; slots from x 450. The cursor's place is yellow; a
   Pokémon on it or carried above hides some corners, so two of its corners
   and a slot's two sides light it. The bars are the drifting background (teal, blue, purple) darkened. *)

type place = Party of int | Cell of { row : int; col : int }

let place_to_string = function
  | Party k -> Printf.sprintf "party %d" k
  | Cell { row; col } -> Printf.sprintf "cell %d,%d" row col

let party_slots = 6
let rows = 5
let columns = 6

type layout = {
  pitch : int;
  top : int;
  party_left : int;
  cell_left : int;
  corner_w : int;
  corner_h : int;
  corner_top : int;  (** 6 px in from the place's top *)
  corner_bottom : int;  (** 8 px in from its bottom *)
  cell_corner_left : int;  (** a slot's corners 6 px in from its sides *)
  cell_corner_right : int;
  party_corner_left : int;  (** a card's 8 px in from its left *)
  party_corner_right : int;  (** and 10 from its right *)
  cell_side_left : int;  (** a slot's sides 6 px in from its left *)
  cell_side_right : int;  (** and 106 *)
  side_top : int;  (** 40 px down: under a carried Pokémon, beside one *)
  side_w : int;
  side_h : int;
  body_party_left : int;
  body_cell_left : int;
  body_top : int;
  body_w : int;
  body_h : int;
}

(* The bodies are the fork's [BoxEmptySlotDetector] boxes: x 0.142 (party)
   or 0.242 plus 0.0656 a column, y 0.201 plus 0.1165 a row, 0.048 by 0.082 of
   the frame. *)
let layout =
  {
    pitch = 126;
    top = 200;
    party_left = 40;
    cell_left = 450;
    corner_w = 20;
    corner_h = 10;
    corner_top = 6;
    corner_bottom = 102;
    cell_corner_left = 6;
    cell_corner_right = 93;
    party_corner_left = 8;
    party_corner_right = 330;
    cell_side_left = 6;
    cell_side_right = 106;
    side_top = 40;
    side_w = 8;
    side_h = 30;
    body_party_left = 273;
    body_cell_left = 465;
    body_top = 217;
    body_w = 92;
    body_h = 89;
  }

let top_bar : Switch.Native_box.t = { x = 318; y = 12; w = 42; h = 30 }
let bottom_bar : Switch.Native_box.t = { x = 60; y = 1035; w = 400; h = 30 }

(* Where the Y and minus hints stand, in English and Traditional Chinese. *)
let hints : Switch.Native_box.t = { x = 1110; y = 1028; w = 190; h = 22 }

(* Between the grid's All Boxes and Search buttons, under the menu's dialog. *)
let dialog : Switch.Native_box.t = { x = 810; y = 900; w = 45; h = 45 }

(* The header's text right of its middle: the digits from x 870 ("盒子 3 2")
   to 917, under the end of "Box" or "盒子"; rows 134 to 162. *)
let number : Switch.Native_box.t = { x = 850; y = 126; w = 110; h = 44 }
let top_bar_id = "sv.box_screen_top_bar"
let bottom_bar_id = "sv.box_screen_bottom_bar"
let hints_id = "sv.box_screen_hints"
let dialog_id = "sv.box_screen_dialog"
let number_id = "sv.box_screen_number"

let place_id = function
  | Party k -> Printf.sprintf "sv.box_screen_party%d" k
  | Cell { row; col } -> Printf.sprintf "sv.box_screen_cell%d%d" row col

let corner_id place i = Printf.sprintf "%s_corner%d" (place_id place) i
let side_id place i = Printf.sprintf "%s_side%d" (place_id place) i
let body_id place = place_id place ^ "_body"

let all_places =
  List.init party_slots (fun k -> Party k)
  @ List.concat_map
      (fun row -> List.init columns (fun col -> Cell { row; col }))
      (List.init rows Fun.id)

let top_left = function
  | Party k -> (layout.party_left, layout.top + (k * layout.pitch))
  | Cell { row; col } ->
      ( layout.cell_left + (col * layout.pitch),
        layout.top + (row * layout.pitch) )

let corners place =
  let x, y = top_left place in
  let left, right =
    match place with
    | Party _ -> (layout.party_corner_left, layout.party_corner_right)
    | Cell _ -> (layout.cell_corner_left, layout.cell_corner_right)
  in
  List.mapi
    (fun i (dx, dy) ->
      ( corner_id place i,
        ({ x = x + dx; y = y + dy; w = layout.corner_w; h = layout.corner_h }
          : Switch.Native_box.t) ))
    [
      (left, layout.corner_top);
      (right, layout.corner_top);
      (left, layout.corner_bottom);
      (right, layout.corner_bottom);
    ]

(* A slot's two sides at mid-height: a Pokémon carried over a filled slot
   hides its top corners and the one in it its bottom ones. *)
let side_box (x, y) dx : Switch.Native_box.t =
  { x = x + dx; y = y + layout.side_top; w = layout.side_w; h = layout.side_h }

let sides place =
  match place with
  | Party _ -> []
  | Cell _ ->
      let at = top_left place in
      [
        (side_id place 0, side_box at layout.cell_side_left);
        (side_id place 1, side_box at layout.cell_side_right);
      ]

let highlight place = corners place @ sides place

let body place : Switch.Native_box.t =
  let w = layout.body_w and h = layout.body_h in
  match place with
  | Party k ->
      {
        x = layout.body_party_left;
        y = layout.body_top + (k * layout.pitch);
        w;
        h;
      }
  | Cell { row; col } ->
      {
        x = layout.body_cell_left + (col * layout.pitch);
        y = layout.body_top + (row * layout.pitch);
        w;
        h;
      }

let probes ~picture =
  let colour (id, box) = Switch.Box_color.probe ~picture ~id box in
  List.concat_map colour
    [
      (top_bar_id, top_bar);
      (bottom_bar_id, bottom_bar);
      (hints_id, hints);
      (dialog_id, dialog);
    ]
  @ Digit_shapes.probe ~picture ~id:number_id number
  @ List.concat_map
      (fun place ->
        List.concat_map colour ((body_id place, body place) :: highlight place))
      all_places

let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev
let brightest (c : Wire.rgb) = Float.max c.r (Float.max c.g c.b)

type flat_dark = { max_channel : float; max_spread : float }

(* The bars: every channel 106 at most seen (118 brightened by a tenth),
   spread 8 at most. A Switch dialog's bottom spreads 41, HOME's 117 up; a
   dusk sky's strip is nearly as flat (15) but blue 174. *)
let bar = { max_channel = 140.; max_spread = 12. }

(* The dialog's inside: (20, 40, 45), flat. The screen's background there is
   bright (blue 175 up). *)
let dialog_inside = { max_channel = 70.; max_spread = 10. }

let flat_dark limits (s : Switch.Solid_color.stats) =
  brightest s.mean <= limits.max_channel && spread s <= limits.max_spread

let shown m =
  Switch.Solid_color.holds m top_bar_id (flat_dark bar)
  && Switch.Solid_color.holds m bottom_bar_id (flat_dark bar)

(* A highlighted corner: the menus' yellow, flat. The action menu's lit row
   under a corner spreads 110 up. A slot's body: the fork's empty test. *)
type place_limits = {
  max_corner_spread : float;
  min_lit_corners : int;
  min_occupied_spread : float;
}

let place_limits =
  { max_corner_spread = 25.; min_lit_corners = 2; min_occupied_spread = 20. }

let corner_lit (s : Switch.Solid_color.stats) =
  Menu_colors.yellow s && spread s <= place_limits.max_corner_spread

let place_lit m place =
  let lit (id, _) = Switch.Solid_color.holds m id corner_lit in
  List.length (List.filter lit (highlight place))
  >= place_limits.min_lit_corners

let cursor m =
  if not (shown m) then None
  else
    match List.filter (place_lit m) all_places with
    | [ place ] -> Some place
    | _ -> None

let occupied m place =
  Option.map
    (fun s -> spread s >= place_limits.min_occupied_spread)
    (Switch.Solid_color.stats m (body_id place))

let holding m = shown m && Switch.Solid_color.holds m hints_id (flat_dark bar)

let action_menu_open m =
  shown m && Switch.Solid_color.holds m dialog_id (flat_dark dialog_inside)

(* The header's number: the blobs right to left while each reads as a digit
   on the rightmost's line (top and bottom within 3 px). A lower-case letter's
   top lies lower, a CJK character's higher, so "Box" and "盒子" end it, and
   "盒子 3 2"'s spaced digits read as one number. *)
type number_limits = { line_tolerance : int; max_digits : int; base : int }

let number_limits = { line_tolerance = 3; max_digits = 2; base = 10 }

let on_line (last : Digit_shapes.glyph) (g : Digit_shapes.glyph) =
  abs (g.top - last.top) <= number_limits.line_tolerance
  && abs (g.bottom - last.bottom) <= number_limits.line_tolerance

let rec digits_from last acc = function
  | (g : Digit_shapes.glyph) :: rest
    when List.length acc < number_limits.max_digits && on_line last g -> (
      match g.digit with
      | Some d -> digits_from last (d :: acc) rest
      | None -> acc)
  | _ -> acc

let trailing_number = function
  | last :: _ as glyphs -> (
      match digits_from last [] glyphs with
      | [] -> None
      | ds ->
          Some (List.fold_left (fun n d -> (n * number_limits.base) + d) 0 ds))
  | [] -> None

let box_number m =
  if shown m then
    Option.bind (Digit_shapes.gray m number_id) (fun g ->
        trailing_number (Digit_shapes.blobs_right_to_left g))
  else None
