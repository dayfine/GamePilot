type vector = { x : float; y : float; z : float }
type rotation = { right : vector; down : vector; deep : vector }

let dot a b = (a.x *. b.x) +. (a.y *. b.y) +. (a.z *. b.z)

let cross a b =
  {
    x = (a.y *. b.z) -. (a.z *. b.y);
    y = (a.z *. b.x) -. (a.x *. b.z);
    z = (a.x *. b.y) -. (a.y *. b.x);
  }

let apply r v = { x = dot r.right v; y = dot r.down v; z = dot r.deep v }

let columns r =
  let column part = { x = part r.right; y = part r.down; z = part r.deep } in
  (column (fun v -> v.x), column (fun v -> v.y), column (fun v -> v.z))

let back r =
  let right, down, deep = columns r in
  { right; down; deep }

let after r first =
  let turned = back first in
  let row v = apply turned v in
  { right = row r.right; down = row r.down; deep = row r.deep }

let about_down angle =
  let c = cos angle and s = sin angle in
  {
    right = { x = c; y = 0.; z = s };
    down = { x = 0.; y = 1.; z = 0. };
    deep = { x = -.s; y = 0.; z = c };
  }

let about_right angle =
  let c = cos angle and s = sin angle in
  {
    right = { x = 1.; y = 0.; z = 0. };
    down = { x = 0.; y = c; z = -.s };
    deep = { x = 0.; y = s; z = c };
  }

let about_deep angle =
  let c = cos angle and s = sin angle in
  {
    right = { x = c; y = -.s; z = 0. };
    down = { x = s; y = c; z = 0. };
    deep = { x = 0.; y = 0.; z = 1. };
  }

let half_round_deg = 180.
let degrees radians = half_round_deg /. Float.pi *. radians
let radians degrees = degrees *. Float.pi /. half_round_deg
