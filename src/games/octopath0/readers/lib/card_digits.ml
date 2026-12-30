(* The light glyphs are cut apart. A '1' and a '/' are told by how narrow they
   are; any other glyph is compared with the nine other digits' shapes. *)

type picture = { width : int; height : int; pixels : string }

(* The grid a glyph is compared on. *)
let columns = 6
let grid_rows = 9
let full_cell = 9.

(* How much of each cell each digit covers, in ninths, row by row: the mean of
   some 550 glyphs from five captures of the ship's menu. *)
let shapes =
  [
    ('0', "038850294393760036930029920009920019850028481065058871");
    ('2', "048830473492210055000074000291000840007500068000699998");
    ('3', "049740462392100065000292009980000167000019300048698961");
    ('4', "000490000890007690047290181290640290999999101291000290");
    ('5', "498892484441460000474410496693010047000039400056698961");
    ('6', "004860058420481000844430986593940038920029570057069871");
    ('7', "999998444477000174000470000820006700019100056000281000");
    ('8', "038840283283470055194483188991761047920019870048168871");
    ('9', "048740583483930037920039771179158658000056000282098730");
  ]

type limits = {
  dark_share : float;  (** the background is this far up the sorted pixels *)
  light_share : float;  (** and the ink this far *)
  least_contrast : float;
  least_height : int;
  least_area : int;
  one_ratio : float;  (** a '1' is narrower than this, width over height *)
  slash_ratio : float;  (** and a '/' than this *)
  worst_match : float;  (** cells of difference at most *)
}

let limits =
  {
    dark_share = 0.3;
    light_share = 0.99;
    least_contrast = 30.;
    least_height = 14;
    least_area = 15;
    one_ratio = 0.45;
    slash_ratio = 0.6;
    worst_match = 9.;
  }

let level p i = Char.code p.pixels.[i]

(* The level halfway from the background to the ink. *)
let ink_above p =
  let n = p.width * p.height in
  let sorted = Array.init n (level p) in
  Array.sort compare sorted;
  let at share = float_of_int sorted.(int_of_float (share *. float_of_int n)) in
  let dark = at limits.dark_share and light = at limits.light_share in
  if light -. dark < limits.least_contrast then None
  else Some ((dark +. light) /. 2.)

type glyph = {
  x0 : int;
  y0 : int;
  w : int;
  h : int;
  ink : (int * int, unit) Hashtbl.t;
}

let glyph_of points =
  let e = Switch.Ink_blobs.extent points in
  let ink = Hashtbl.create (List.length points) in
  List.iter (fun p -> Hashtbl.replace ink p ()) points;
  { x0 = e.x0; y0 = e.y0; w = e.x1 - e.x0 + 1; h = e.y1 - e.y0 + 1; ink }

let glyphs p =
  match ink_above p with
  | None -> []
  | Some least ->
      let want x y = float_of_int (level p ((y * p.width) + x)) > least in
      Switch.Ink_blobs.(
        components ~w:p.width ~h:p.height ~want ~steps:neighbours8)
      |> List.filter (fun points -> List.length points >= limits.least_area)
      |> List.map glyph_of
      |> List.filter (fun g -> g.h >= limits.least_height)
      |> List.sort (fun a b -> compare a.x0 b.x0)

(* A cell's first pixel and the one after its last, of [size] pixels in
   [cells]. *)
let cell_span ~size ~cells i =
  let first = i * size / cells in
  (first, max (first + 1) ((i + 1) * size / cells))

let coverage g ~column ~row =
  let x0, x1 = cell_span ~size:g.w ~cells:columns column
  and y0, y1 = cell_span ~size:g.h ~cells:grid_rows row in
  let inked = ref 0 in
  for y = y0 to y1 - 1 do
    for x = x0 to x1 - 1 do
      if Hashtbl.mem g.ink (g.x0 + x, g.y0 + y) then incr inked
    done
  done;
  float_of_int !inked /. float_of_int ((x1 - x0) * (y1 - y0))

let difference g shape =
  let cell i =
    let covered = coverage g ~column:(i mod columns) ~row:(i / columns) in
    let expected =
      float_of_int (Char.code shape.[i] - Char.code '0') /. full_cell
    in
    Float.abs (covered -. expected)
  in
  List.fold_left
    (fun sum i -> sum +. cell i)
    0.
    (List.init (columns * grid_rows) Fun.id)

let nearest_digit g =
  let scored = List.map (fun (d, shape) -> (difference g shape, d)) shapes in
  match List.sort compare scored with
  | (off, digit) :: _ when off <= limits.worst_match -> Some digit
  | _ -> None

let character g =
  let ratio = float_of_int g.w /. float_of_int g.h in
  if ratio < limits.one_ratio then Some '1'
  else if ratio < limits.slash_ratio then Some '/'
  else nearest_digit g

let read p =
  match List.map character (glyphs p) with
  | [] -> None
  | characters when List.for_all Option.is_some characters ->
      Some (String.of_seq (List.to_seq (List.filter_map Fun.id characters)))
  | _ -> None

let number p = Option.bind (read p) int_of_string_opt

let out_of p =
  match Option.map (String.split_on_char '/') (read p) with
  | Some [ now; most ] -> (
      match (int_of_string_opt now, int_of_string_opt most) with
      | Some now, Some most when now <= most -> Some (now, most)
      | _ -> None)
  | _ -> None
