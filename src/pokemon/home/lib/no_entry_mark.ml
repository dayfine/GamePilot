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

(* The mark's pink: (245, 92, 134) at its core, (185, 50, 97) to
   (255, 166, 198) across its pixels. *)
type ink_bounds = {
  min_r : int;
  min_g : int;
  min_b : int;
  max_r : int;
  max_g : int;
  max_b : int;
}

let pink =
  { min_r = 160; min_g = 30; min_b = 70; max_r = 255; max_g = 150; max_b = 200 }

let ink : Wire.color_range =
  {
    min = (pink.min_r, pink.min_g, pink.min_b);
    max = (pink.max_r, pink.max_g, pink.max_b);
  }

let home_slots = Box_view.all_slots Home_box

let probe_id (s : Box_view.slot) =
  Printf.sprintf "home.no_entry.%d.%d" s.row s.col

let search_box (s : Box_view.slot) : F.t =
  {
    x = g.first_x + (g.col_pitch * s.col) - g.margin;
    y = g.first_y + (g.row_pitch * s.row) - g.margin;
    w = g.side + (2 * g.margin);
    h = g.side + (2 * g.margin);
  }

let probes template =
  List.map
    (fun s -> F.template_probe ~ink (probe_id s) (search_box s) template)
    home_slots

let max_score = 0.12

let score m (s : Box_view.slot) =
  match s.pane with
  | Home_box -> Option.map fst (F.score m (probe_id s))
  | Game_box -> None

let marked m s =
  Option.fold ~none:false ~some:(fun v -> v <= max_score) (score m s)
