module F = Frame_box

(* An ink template match: the score is the share of pixels whose pink mask
   differs from the mark's (36x36, cut from HOME box 300's first slot). A red
   or pink Pokémon behind the corner fills the mask in other shapes. On the
   test captures of boxes 296-300 under every colour shift, a marked slot
   scores 0.043 at most and any other slot 0.33 at least. *)

(* The mark's 36x36 template's top-left corner over HOME's first slot, and the
   pitch between slots, in 1920x1080 frame pixels. The
   search box reaches [margin] past the template on each side. *)
type mark_geom = {
  first_x : int;
  first_y : int;
  col_pitch : int;
  row_pitch : int;
  side : int;
  margin : int;
}

let g =
  {
    first_x = 151;
    first_y = 197;
    col_pitch = 138;
    row_pitch = 114;
    side = 36;
    margin = 6;
  }

(* The shield's template, the inside of the badge (36x32, cut from HOME box
   61's row 1 column 3, no panel behind it), sits [dx], [dy] from the mark's
   corner; its search box reaches [margin] past it. *)
type shield_geom = { dx : int; dy : int; w : int; h : int; margin : int }

let sg = { dx = 2; dy = 1; w = 36; h = 32; margin = 8 }

(* The mark's pink: (245, 92, 134) at its core, (185, 50, 97) to
   (255, 166, 198) across its pixels. *)
let pink : Box_view.rgb_bounds =
  { min_r = 160; min_g = 30; min_b = 70; max_r = 255; max_g = 150; max_b = 200 }

let ink : Wire.color_range =
  {
    min = (pink.min_r, pink.min_g, pink.min_b);
    max = (pink.max_r, pink.max_g, pink.max_b);
  }

let home_slots = Box_view.all_slots Home_box

let probe_id (s : Box_view.slot) =
  Printf.sprintf "home.no_entry.%d.%d" s.row s.col

let shield_probe_id (s : Box_view.slot) =
  Printf.sprintf "home.no_entry_shield.%d.%d" s.row s.col

let corner (s : Box_view.slot) =
  (g.first_x + (g.col_pitch * s.col), g.first_y + (g.row_pitch * s.row))

let search_box s : F.t =
  let x, y = corner s in
  {
    x = x - g.margin;
    y = y - g.margin;
    w = g.side + (2 * g.margin);
    h = g.side + (2 * g.margin);
  }

let shield_box s : F.t =
  let x, y = corner s in
  {
    x = x + sg.dx - sg.margin;
    y = y + sg.dy - sg.margin;
    w = sg.w + (2 * sg.margin);
    h = sg.h + (2 * sg.margin);
  }

(* The shield is matched on its colours: its gold, white and purple art is the
   same on every slot, and no panel shows inside the template. *)
let probes ~mark ~shield =
  List.map
    (fun s -> F.template_probe ~ink (probe_id s) (search_box s) mark)
    home_slots
  @ List.map
      (fun s -> F.template_probe (shield_probe_id s) (shield_box s) shield)
      home_slots

let max_score = 0.12

(* On the test captures under every colour shift, a shield scores 0.0074 at
   most and any other slot 0.060 at least (0.057 on the game's dimmed box,
   with a '?' badge). *)
let max_shield_score = 0.02

let home_score id m (s : Box_view.slot) =
  match s.pane with
  | Home_box -> Option.map fst (F.score m (id s))
  | Game_box -> None

let score = home_score probe_id
let shield_score = home_score shield_probe_id
let at_most limit = Option.fold ~none:false ~some:(fun v -> v <= limit)
let marked m s = at_most max_score (score m s)
let shielded m s = at_most max_shield_score (shield_score m s)
let no_entry m s = marked m s || shielded m s
