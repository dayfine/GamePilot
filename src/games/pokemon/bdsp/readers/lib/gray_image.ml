type t = { width : int; height : int; pixels : string }

let of_probe = function
  | Wire.Gray_pixels { width; height; pixels } -> Some { width; height; pixels }
  | _ -> None

let get t x y = Char.code (String.unsafe_get t.pixels ((y * t.width) + x))

let crop t ~x ~y ~w ~h =
  if x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > t.width || y + h > t.height
  then None
  else
    let rows =
      List.init h (fun r -> String.sub t.pixels (((y + r) * t.width) + x) w)
    in
    Some { width = w; height = h; pixels = String.concat "" rows }

let sums_of template =
  let n = float_of_int (template.width * template.height) in
  let sum = ref 0. in
  String.iter
    (fun c -> sum := !sum +. float_of_int (Char.code c))
    template.pixels;
  let mean = !sum /. n in
  let energy = ref 0. in
  String.iter
    (fun c ->
      let d = float_of_int (Char.code c) -. mean in
      energy := !energy +. (d *. d))
    template.pixels;
  (n, mean, !energy)

(* Σ (t - mean_t) * i, Σ i and Σ i² over the placement: with them the window's
   own zero-mean sums need no second pass. *)
let window_sums t ~template ~t_mean ~x ~y =
  let cross = ref 0. and sum = ref 0. and sq = ref 0. in
  for r = 0 to template.height - 1 do
    for c = 0 to template.width - 1 do
      let v = float_of_int (get t (x + c) (y + r)) in
      let tv = float_of_int (get template c r) -. t_mean in
      cross := !cross +. (tv *. v);
      sum := !sum +. v;
      sq := !sq +. (v *. v)
    done
  done;
  (!cross, !sum, !sq)

let ncc_with t ~template ~sums:(n, t_mean, t_energy) ~x ~y =
  let cross, sum, sq = window_sums t ~template ~t_mean ~x ~y in
  let w_energy = sq -. (sum *. sum /. n) in
  let denominator = sqrt (t_energy *. w_energy) in
  if denominator <= 0. || Float.is_nan denominator then 0.
  else Float.max (-1.) (Float.min 1. (cross /. denominator))

let ncc_at t ~template ~x ~y =
  ncc_with t ~template ~sums:(sums_of template) ~x ~y

type placement = { score : float; x : int; y : int }

let better best candidate =
  match best with
  | Some b when b.score >= candidate.score -> best
  | _ -> Some candidate

let best_ncc t ~template ~x ~y ~reach =
  let sums = sums_of template in
  let x0 = max 0 (x - reach) and y0 = max 0 (y - reach) in
  let x1 = min (t.width - template.width) (x + reach) in
  let y1 = min (t.height - template.height) (y + reach) in
  let best = ref None in
  for py = y0 to y1 do
    for px = x0 to x1 do
      let score = ncc_with t ~template ~sums ~x:px ~y:py in
      best := better !best { score; x = px; y = py }
    done
  done;
  !best
