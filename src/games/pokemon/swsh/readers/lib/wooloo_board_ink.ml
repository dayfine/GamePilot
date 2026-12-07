type gray = { width : int; height : int; pixels : string }
type area = { left : int; top : int; right : int; bottom : int }
type mask = { w : int; h : int; on : bool array }

type limits = {
  dark_percentile : float;
  dark_above : int;
  bright_percentile : float;
  min_contrast : int;
}

let limits =
  {
    dark_percentile = 0.05;
    dark_above = 30;
    bright_percentile = 0.99;
    min_contrast = 50;
  }

let grey g x y = Char.code g.pixels.[(y * g.width) + x]
let levels = 256

(* The grey at fraction [p] of the values, from their histogram. *)
let percentile values p =
  let counts = Array.make levels 0 in
  List.iter (fun v -> counts.(v) <- counts.(v) + 1) values;
  let rank =
    int_of_float (p *. float_of_int (max 0 (List.length values - 1)))
  in
  let rec find v seen =
    let seen = seen + counts.(v) in
    if seen > rank || v = levels - 1 then v else find (v + 1) seen
  in
  find 0 0

let all_greys g =
  List.init (g.width * g.height) (fun i -> Char.code g.pixels.[i])

let inside a (x, y) = x >= a.left && x <= a.right && y >= a.top && y <= a.bottom

(* The dark component with the most pixels in the blob's area. *)
(* The panel: the 4-connected component of pixels at most 30 grey above the
   box's 5th percentile with the most pixels in the blob's box. *)
let panel g ~blob =
  let cut =
    percentile (all_greys g) limits.dark_percentile + limits.dark_above
  in
  Switch.Ink_blobs.components ~w:g.width ~h:g.height
    ~want:(fun x y -> grey g x y <= cut)
    ~steps:Switch.Ink_blobs.neighbours4
  |> List.map (fun pts -> (List.length (List.filter (inside blob) pts), pts))
  |> List.fold_left
       (fun best (n, pts) ->
         match best with Some (b, _) when b >= n -> best | _ -> Some (n, pts))
       None
  |> fun best ->
  Option.bind best (fun (n, pts) -> if n = 0 then None else Some pts)

(* Per row the first and last column of the panel, and per column its first and
   last row: the spans a pixel must lie in to be enclosed. *)
let spans g pts =
  let rows = Array.make g.height (g.width, -1)
  and columns = Array.make g.width (g.height, -1) in
  let widen spans i v =
    let lo, hi = spans.(i) in
    spans.(i) <- (min lo v, max hi v)
  in
  List.iter
    (fun (x, y) ->
      widen rows y x;
      widen columns x y)
    pts;
  (rows, columns)

let enclosed g pts =
  let rows, columns = spans g pts in
  let dark = Array.make (g.width * g.height) false in
  List.iter (fun (x, y) -> dark.((y * g.width) + x) <- true) pts;
  fun x y ->
    let x0, x1 = rows.(y) and y0, y1 = columns.(x) in
    (not dark.((y * g.width) + x)) && x > x0 && x < x1 && y > y0 && y < y1

let inner_greys g within =
  List.init (g.width * g.height) (fun i -> (i mod g.width, i / g.width))
  |> List.filter (fun (x, y) -> within x y)
  |> List.map (fun (x, y) -> grey g x y)

let mask g within cut =
  let on =
    Array.init (g.width * g.height) (fun i ->
        let x = i mod g.width and y = i / g.width in
        within x y && grey g x y >= cut)
  in
  { w = g.width; h = g.height; on }

(* Ink: pixels the panel encloses in their row and column, at least halfway
   from the panel's median grey to the inside's 99th percentile; nothing when
   the inside is within 50 grey of the panel. *)
let panel_ink g pts =
  let within = enclosed g pts in
  let inner = inner_greys g within in
  let base = percentile (List.map (fun (x, y) -> grey g x y) pts) 0.5 in
  let bright = percentile inner limits.bright_percentile in
  if inner = [] || bright - base < limits.min_contrast then None
  else Some (mask g within ((base + bright + 1) / 2))

let ink g ~blob = Option.bind (panel g ~blob) (panel_ink g)

(* Each pixel set when [any] (grow) or every (shrink) pixel of its run of
   [2r + 1] along one axis is; pixels past the edge count as unset when
   growing and set when shrinking. *)
let pass m r ~grow ~across =
  let get x y =
    if x < 0 || y < 0 || x >= m.w || y >= m.h then not grow
    else m.on.((y * m.w) + x)
  in
  let on =
    Array.init (m.w * m.h) (fun i ->
        let x = i mod m.w and y = i / m.w in
        let at d = if across then get (x + d) y else get x (y + d) in
        let run = List.init ((2 * r) + 1) (fun k -> at (k - r)) in
        if grow then List.exists Fun.id run else List.for_all Fun.id run)
  in
  { m with on }

let closed m r =
  if r <= 0 then m
  else
    let grown =
      pass (pass m r ~grow:true ~across:true) r ~grow:true ~across:false
    in
    pass (pass grown r ~grow:false ~across:true) r ~grow:false ~across:false
