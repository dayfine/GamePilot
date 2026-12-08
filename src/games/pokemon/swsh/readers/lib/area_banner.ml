(* At 1080p the bar spans y 891..993 out to the frame's right edge, crimson
   (about 215, 34, 85) with lighter stripes near its left end; the band under
   it is dark grey (about 60, 59, 59). The name is white ink with a dark
   crimson shadow, centred near x 1504 once the banner stops. A column of the
   strip is the bar's when its white and crimson shares add up to
   [min_bar_cover]; the menus' red screen fails the band. *)
let bar_end : Switch.Native_box.t = { x = 1800; y = 900; w = 100; h = 84 }
let band : Switch.Native_box.t = { x = 1850; y = 1008; w = 60; h = 30 }
let strip : Switch.Native_box.t = { x = 1080; y = 900; w = 840; h = 90 }
let bar_id = "swsh.area_banner_bar"
let band_id = "swsh.area_banner_band"
let ink_id = "swsh.area_banner_ink"
let red_id = "swsh.area_banner_red"
let crimson : Wire.rgb = { r = 0.64; g = 0.10; b = 0.26 }
let max_crimson_distance = 0.08
let max_bar_spread = 40.
let max_band_sum = 300.
let max_band_spread = 40.

let ink : Wire.Line_shares.test =
  [
    { weights = (0, 1, 0); op = Greater; value = 150 };
    { weights = (0, 0, 1); op = Greater; value = 150 };
  ]

let red : Wire.Line_shares.test =
  [
    { weights = (1, 0, 0); op = Greater; value = 90 };
    { weights = (1, -1, 0); op = Greater; value = 40 };
  ]

let line_probe ~picture ~id test =
  match Switch.Native_box.probe_box ~picture strip with
  | Some box ->
      Result.to_list (Wire.line_shares_probe ~id ~box ~delivery:Every ~test)
  | None -> []

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:bar_id bar_end
  @ Switch.Box_color.probe ~picture ~id:band_id band
  @ line_probe ~picture ~id:ink_id ink
  @ line_probe ~picture ~id:red_id red

let is_band (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.mean <= max_band_sum
  && Switch.Solid_color.sum s.stddev <= max_band_spread

let shown m =
  let read = Switch.Solid_color.stats m in
  match (read bar_id, read band_id) with
  | Some bar, Some band ->
      Switch.Box_color.is_solid ~ratio:crimson
        ~max_distance:max_crimson_distance ~max_stddev_sum:max_bar_spread bar
      && is_band band
  | _ -> false

type signature = { width : float; profile : float list }

let min_bar_cover = 0.8
let min_ink = 0.04
let centre = 0.505
let max_off_centre = 0.02
let parts = 8

let columns m id =
  match Effects.probe m id with
  | Some (Wire.Line_shares t) -> Some (Array.of_list t.columns)
  | _ -> None

(* The first column of the bar's run out to the strip's right end. *)
let bar_start ink red =
  let rec go i =
    if i > 0 && ink.(i - 1) +. red.(i - 1) >= min_bar_cover then go (i - 1)
    else i
  in
  go (Array.length ink)

(* The first and last ink columns from [start] on. *)
let ink_span ink start =
  let n = Array.length ink in
  let rec first i = if i >= n || ink.(i) >= min_ink then i else first (i + 1) in
  let rec last i =
    if i < start || ink.(i) >= min_ink then i else last (i - 1)
  in
  let a = first start in
  if a >= n then None else Some (a, last (n - 1))

let mean ink lo hi =
  let sum = ref 0. in
  for k = lo to hi - 1 do
    sum := !sum +. ink.(k)
  done;
  !sum /. float_of_int (hi - lo)

let profile ink a b =
  let n = b - a + 1 in
  let part i = mean ink (a + (i * n / parts)) (a + ((i + 1) * n / parts)) in
  let raw = List.init parts part in
  let avg = List.fold_left ( +. ) 0. raw /. float_of_int parts in
  List.map (fun v -> v /. avg) raw

let settled n start (a, b) =
  let mid = float_of_int (a + b + 1) /. 2. /. float_of_int n in
  start < a && b - a + 1 >= parts && Float.abs (mid -. centre) <= max_off_centre

let signature_of ink red =
  let n = Array.length ink in
  let start = bar_start ink red in
  match ink_span ink start with
  | Some (a, b) when Array.length red = n && settled n start (a, b) ->
      Some
        {
          width = float_of_int (b - a + 1) /. float_of_int n;
          profile = profile ink a b;
        }
  | _ -> None

let read m =
  if not (shown m) then None
  else
    match (columns m ink_id, columns m red_id) with
    | Some ink, Some red -> signature_of ink red
    | _ -> None

let signature_to_string s =
  Printf.sprintf "width %.3f profile %s" s.width
    (String.concat " " (List.map (Printf.sprintf "%.2f") s.profile))

(* The mean of each area's frames in test/images/area_banner (Shield): the
   name's width, then a field per eighth of the name so each value is named. *)
type eighths = {
  width : float;
  e1 : float;
  e2 : float;
  e3 : float;
  e4 : float;
  e5 : float;
  e6 : float;
  e7 : float;
  e8 : float;
}

let signature_of_eighths (e : eighths) : signature =
  {
    width = e.width;
    profile = [ e.e1; e.e2; e.e3; e.e4; e.e5; e.e6; e.e7; e.e8 ];
  }

let wedgehurst =
  {
    width = 0.304;
    e1 = 1.15;
    e2 = 1.14;
    e3 = 1.00;
    e4 = 1.34;
    e5 = 0.95;
    e6 = 0.82;
    e7 = 0.69;
    e8 = 0.90;
  }

let bridge_field =
  {
    width = 0.307;
    e1 = 1.35;
    e2 = 0.87;
    e3 = 1.25;
    e4 = 1.14;
    e5 = 0.39;
    e6 = 0.84;
    e7 = 0.98;
    e8 = 1.17;
  }

let north_lake_miloch =
  {
    width = 0.475;
    e1 = 1.23;
    e2 = 0.88;
    e3 = 0.97;
    e4 = 0.91;
    e5 = 0.82;
    e6 = 1.19;
    e7 = 1.06;
    e8 = 0.95;
  }

let motostoke_riverbank =
  {
    width = 0.546;
    e1 = 1.22;
    e2 = 0.95;
    e3 = 0.94;
    e4 = 1.10;
    e5 = 0.89;
    e6 = 0.84;
    e7 = 1.02;
    e8 = 1.03;
  }

let stony_wilderness =
  {
    width = 0.439;
    e1 = 1.04;
    e2 = 0.95;
    e3 = 0.70;
    e4 = 1.18;
    e5 = 1.09;
    e6 = 1.18;
    e7 = 0.91;
    e8 = 0.94;
  }

let dusty_bowl =
  {
    width = 0.279;
    e1 = 1.39;
    e2 = 0.86;
    e3 = 1.08;
    e4 = 0.99;
    e5 = 0.58;
    e6 = 1.09;
    e7 = 0.84;
    e8 = 1.17;
  }

let measured =
  [
    ("Wedgehurst", signature_of_eighths wedgehurst);
    ("Bridge Field", signature_of_eighths bridge_field);
    ("North Lake Miloch", signature_of_eighths north_lake_miloch);
    ("Motostoke Riverbank", signature_of_eighths motostoke_riverbank);
    ("Stony Wilderness", signature_of_eighths stony_wilderness);
    ("Dusty Bowl", signature_of_eighths dusty_bowl);
  ]

let max_width_gap = 0.015
let max_profile_gap = 0.3

let matches (seen : signature) (expected : signature) =
  Float.abs (seen.width -. expected.width) <= max_width_gap
  && List.for_all2
       (fun a b -> Float.abs (a -. b) <= max_profile_gap)
       seen.profile expected.profile

let area m =
  match read m with
  | None -> None
  | Some seen ->
      List.find_map
        (fun (name, expected) ->
          if matches seen expected then Some name else None)
        measured

let shows_signature expected m =
  match read m with Some seen -> matches seen expected | None -> false

let shows name =
  match List.assoc_opt name measured with
  | None ->
      Error
        (Printf.sprintf "no measured area-banner signature for %S (known: %s)"
           name
           (String.concat ", " (List.map fst measured)))
  | Some expected -> Ok (fun m -> shows_signature expected m)
