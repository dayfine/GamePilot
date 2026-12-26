open Hut_walls

type t = Hut_walls.row = {
  left : float;
  right : float;
  top : float;
  feet : float;
  walls : int;
}

let ( let* ) = Option.bind

type row_rule = {
  one_height : float;
      (** two walls' feet differ by less, of the higher one's height *)
  least_walls : int;  (** one or two white patches may be rocks *)
  least_wide : float;  (** the row, of its height *)
  sure_walls : int;  (** enough when each shows the stripe *)
  sure_wide : float;
  sure_striped : float;
  striped : float;  (** of the row's columns; white rocks show none *)
  below_the_edge : float;  (** the huts stand where the grass ends *)
}

let row_rule =
  {
    one_height = 0.35;
    least_walls = 3;
    least_wide = 1.6;
    sure_walls = 2;
    sure_wide = 1.3;
    sure_striped = 0.8;
    striped = 0.3;
    below_the_edge = 36.;
  }

(* The player's head sways between two columns and hides what stands straight
   ahead: a row whose middle it hides is told by the wall on either side. *)
type head_rule = {
  near : float;  (** each wall ends this near to it, of the wall's height *)
  hair : Switch.Native_box.t;
  hair_v : int;
  hair_share : float;  (** dark, of the lowest third of the walls' rows *)
}

let head_rule =
  {
    near = 0.5;
    hair = { x = 930; y = 0; w = 57; h = looked_at };
    hair_v = 89;
    hair_share = 0.6;
  }

let hair_id = "sv.station_huts.hair"
let least_hair_area = 50.

let probes ~picture =
  let hair =
    Wire.Blob_find.
      {
        low = (0, 0, 0);
        high = (head_rule.hair_v, head_rule.hair_v, head_rule.hair_v);
      }
  in
  Hut_walls.probes ~picture
  @ Switch.Find_probe.probe ~picture ~id:hair_id head_rule.hair
      (Wire.Blob_find.params ~filters:[ hair ] ~min_area:least_hair_area ())

let of_one_height row w =
  Float.abs (w.feet -. row.feet)
  < row_rule.one_height *. Float.max (high row) (high w)

let joined row w =
  {
    left = row.left;
    right = w.right;
    top = Float.min row.top w.top;
    feet = Float.max row.feet w.feet;
    walls = row.walls + 1;
  }

let stands_for_huts (row, all_sure) =
  let r = row_rule in
  let shape = wide row /. high row in
  (all_sure && row.walls >= r.sure_walls && shape > r.sure_wide)
  || (row.walls >= r.least_walls && shape > r.least_wide && whole row)

(* The row that begins with [first], through the walls right of it. *)
let row_from light (first, first_sure) others =
  List.fold_left
    (fun (row, all_sure) (w, sure) ->
      let near = between_walls light *. Float.max (high row) (high w) in
      if
        w.left -. row.right < near && of_one_height row w && w.right > row.right
      then (joined row w, all_sure && sure)
      else (row, all_sure))
    (first, first_sure) others

let rec rows_of light = function
  | [] -> []
  | first :: others ->
      let rows = rows_of light others in
      let row = row_from light first others in
      if stands_for_huts row then fst row :: rows else rows

let widest_row m light =
  let told_apart =
    List.map
      (fun w -> (w, striped m light w >= row_rule.sure_striped))
      (Hut_walls.walls m light Everywhere)
  in
  let wider best row =
    match best with Some b when wide b >= wide row -> best | _ -> Some row
  in
  let* best = List.fold_left wider None (rows_of light told_apart) in
  if striped m light best >= row_rule.striped then Some best else None

let thirds = 3.

(* The head, and not the view, fills the lowest third of these rows. *)
let head_at m ~top ~feet =
  let from = feet -. ((feet -. top) /. thirds) in
  let dark acc (b : Wire.Blob_find.blob) =
    let rows = Float.min feet (b.y +. b.h) -. Float.max from b.y in
    acc +. (Float.max 0. rows *. b.w *. b.fill)
  in
  let area = (feet -. from) *. float_of_int head_rule.hair.w in
  List.fold_left dark 0. (Switch.Find_probe.read m hair_id)
  >= head_rule.hair_share *. area

let away_from_the_head part w =
  match part with
  | Right_of_head -> w.left -. float_of_int head_right
  | Everywhere | Left_of_head -> float_of_int head_left -. w.right

let near_the_head m light part =
  List.filter
    (fun w -> whole w && away_from_the_head part w < head_rule.near *. high w)
    (Hut_walls.walls m light part)

(* The row of a wall on either side of the head. *)
let around_the_head m light a b =
  let top = Float.min a.top b.top and feet = Float.min a.feet b.feet in
  let shown w = striped m light w *. wide w in
  if
    of_one_height a b && head_at m ~top ~feet
    && shown a +. shown b >= row_rule.striped *. (wide a +. wide b)
  then Some (joined a b)
  else None

let row_behind_the_head m light =
  let left = near_the_head m light Left_of_head in
  match (List.rev left, near_the_head m light Right_of_head) with
  | a :: _, b :: _ -> around_the_head m light a b
  | _ -> None

let read m ~edge =
  let found light =
    let row =
      match widest_row m light with
      | Some row -> Some row
      | None -> row_behind_the_head m light
    in
    Option.map (fun row -> (light, row)) row
  in
  let* light, row =
    match found sun with Some f -> Some f | None -> found shade
  in
  let stands =
    match edge with
    | Some edge -> row.feet <= edge +. row_rule.below_the_edge
    | None ->
        row.walls >= row_rule.least_walls
        && striped m light row >= row_rule.sure_striped
  in
  if stands then Some row else None

let middle_column = float_of_int Switch.Native_box.frame_width /. 2.

let degrees_right huts =
  Grass_edge.degrees_off (((huts.left +. huts.right) /. 2.) -. middle_column)
