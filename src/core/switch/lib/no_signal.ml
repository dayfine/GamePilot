open Solid_color

type band = { r : bool; g : bool; b : bool }

(* The card's bars, left to right: white, yellow, cyan, green, magenta, red,
   blue, black. *)
let bands =
  [
    { r = true; g = true; b = true };
    { r = true; g = true; b = false };
    { r = false; g = true; b = true };
    { r = false; g = true; b = false };
    { r = true; g = false; b = true };
    { r = true; g = false; b = false };
    { r = false; g = false; b = true };
    { r = false; g = false; b = false };
  ]

let band_width = 1. /. float_of_int (List.length bands)

(* Each strip keeps this share of the frame clear of its band's edges, where
   the card's scaler blends two bars, and the top and bottom likewise. *)
let inset = 0.02
let top = 0.05
let id k = Printf.sprintf "no_signal.band%d" k

let strip k : Wire.box =
  {
    x = (float_of_int k *. band_width) +. inset;
    y = top;
    w = band_width -. (2. *. inset);
    h = 1. -. (2. *. top);
  }

let probes ~picture =
  List.filter_map
    (fun k ->
      Option.map
        (fun box -> Wire.color_stats_probe ~id:(id k) ~box ~delivery:Every)
        (Picture_box.clipped ~picture (strip k)))
    (List.init (List.length bands) Fun.id)

type margins = { weakest_on : float; strongest_off : float; noisiest : float }

(* Headroom on console A's capture of the bars (test/images/no-signal-bars.png,
   with its shifted versions): on channels read 228 at least (253 unshifted)
   against 160, off channels 22 at most (10 unshifted) against 96, every
   strip's stddev 0 against 10. *)
let on_min = 160.
let off_max = 96.
let max_stddev_sum = solid_max_stddev

let strip_margins (band : band) (s : stats) =
  let channels =
    [ (band.r, s.mean.r); (band.g, s.mean.g); (band.b, s.mean.b) ]
  in
  let pick on =
    List.filter_map (fun (o, v) -> if o = on then Some v else None) channels
  in
  {
    weakest_on = List.fold_left Float.min Float.infinity (pick true);
    strongest_off = List.fold_left Float.max Float.neg_infinity (pick false);
    noisiest = sum s.stddev;
  }

let worst a b =
  {
    weakest_on = Float.min a.weakest_on b.weakest_on;
    strongest_off = Float.max a.strongest_off b.strongest_off;
    noisiest = Float.max a.noisiest b.noisiest;
  }

let margins m =
  let strips =
    List.mapi
      (fun k band -> Option.map (strip_margins band) (stats m (id k)))
      bands
  in
  match List.filter_map Fun.id strips with
  | first :: rest when List.length rest + 1 = List.length bands ->
      Some (List.fold_left worst first rest)
  | _ -> None

let shown m =
  match margins m with
  | Some g ->
      g.weakest_on >= on_min && g.strongest_off <= off_max
      && g.noisiest <= max_stddev_sum
  | None -> false

let message =
  "the capture shows no signal (the card's colour bars): check the console is \
   on and awake, docked, and its HDMI cable plugged in"
