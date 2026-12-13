(* Great Tusk's crimson and violet are colours that sand, rock and sky do not
   have: the largest blob and every blob near it are the Titan when they hold
   enough pixels. Limits: a Titan inside the dust it raises is not seen (its
   colours wash out), nor one narrower than about 5% of the screen. A town's
   signs, violet flowers in grass, the ride when the camera pulls far back,
   and a battle's or a menu's pictures carry the same colours: read it on
   sand in the overworld only. *)

let id = "sv.titan_in_view"

let search_box =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 0.45 }

(* Great Tusk's spikes and toes are crimson (about 185, 70, 110), its back
   plates violet (about 80, 62, 120): red over green and blue well over green.
   Sand is red over green with blue far under; rock and cliff in shade have
   green over red; the ride's red has blue under green. One box over red,
   green and blue cannot say "over green", so each colour is sliced along
   green, 30 wide in steps of 15, and the other channels are set from the
   slice's top green: crimson's red 30 or more over it and blue 20 to 100
   over; violet's red from 5 under to 50 over and blue 35 to 110 over. *)
let slice_width = 30
let slice_step = 15
let channel_max = 255
let clamp v = max 0 (min channel_max v)

(* A colour's slices: the other channels' ends, from the slice's top green. *)
type slicing = {
  first_green : int;
  slices : int;
  red_low : int;
  red_high : int;
  blue_low : int;
  blue_high : int;
}

let crimson =
  {
    first_green = 15;
    slices = 10;
    red_low = 30;
    red_high = channel_max;
    blue_low = 20;
    blue_high = 100;
  }

let violet =
  {
    first_green = 30;
    slices = 8;
    red_low = -5;
    red_high = 50;
    blue_low = 35;
    blue_high = 110;
  }

let slice s i : Wire.Blob_find.filter =
  let g = s.first_green + (i * slice_step) in
  let top = g + slice_width in
  {
    low = (clamp (top + s.red_low), g, clamp (top + s.blue_low));
    high = (clamp (top + s.red_high), top, clamp (top + s.blue_high));
  }

let ranges s = List.init s.slices (slice s)
let bands = ranges crimson @ ranges violet

(* At 1080p. A far Titan's pieces are a few 640-wide pixels each (9 game
   pixels apiece), so the probe keeps blobs from 18 pixels. *)
let min_blob_area = 18.

(* The ride's crest and the rider's pack are crimson and violet too, and reach
   into the search box's bottom in the middle of the screen. *)
let ride_left = 0.38
let ride_right = 0.62
let ride_top = 0.36

(* A blob joins the Titan when it is within 5% of the screen's width of the
   box so far, or within half the box's longer side. *)
let reach = 0.05
let half = 0.5

(* On the test frames the Titan's blobs sum to 900 pixels or more (153 or more
   on their shifted copies); sand, rock, boulders and dusk cliffs with no
   Titan sum to none (27 or less shifted). A wild Pokémon with pink on it,
   close to the camera as a fled battle ends, sums to 54, and to more than the
   limit on some shifted copies: the reader is for the overworld. *)
let min_strength = 100.

(* A distant flag is a line 1 to 2 pixels of a 640-wide frame high (3 to 6
   here); the Titan's box is 57 pixels high or more on the test frames. *)
let min_height_px = 9.
let frame_w = float_of_int Switch.Native_box.frame_width
let frame_h = float_of_int Switch.Native_box.frame_height
let min_height = min_height_px /. frame_h

type sighting = {
  x_offset : float;
  box : Switch.Native_box.fractions;
  strength : float;
}

type blob = Wire.Blob_find.blob
type extent = { x0 : float; y0 : float; x1 : float; y1 : float }

let area (b : blob) = b.w *. b.h *. b.fill
let extent (b : blob) = { x0 = b.x; y0 = b.y; x1 = b.x +. b.w; y1 = b.y +. b.h }

let on_ride (b : blob) =
  let cx = (b.x +. (b.w *. half)) /. frame_w in
  let cy = (b.y +. (b.h *. half)) /. frame_h in
  cx >= ride_left && cx <= ride_right && cy >= ride_top

let near e (b : blob) =
  let gap =
    Float.max (reach *. frame_w)
      (half *. Float.max (e.x1 -. e.x0) (e.y1 -. e.y0))
  in
  b.x <= e.x1 +. gap
  && b.x +. b.w >= e.x0 -. gap
  && b.y <= e.y1 +. gap
  && b.y +. b.h >= e.y0 -. gap

let joined e (b : blob) =
  {
    x0 = Float.min e.x0 b.x;
    y0 = Float.min e.y0 b.y;
    x1 = Float.max e.x1 (b.x +. b.w);
    y1 = Float.max e.y1 (b.y +. b.h);
  }

(* The box grown over every blob near it, again while it grows, and the
   pixels of the blobs it took. *)
let rec grown (e, strength) blobs =
  match List.partition (near e) blobs with
  | [], _ -> (e, strength)
  | taken, rest ->
      grown
        ( List.fold_left joined e taken,
          List.fold_left (fun sum b -> sum +. area b) strength taken )
        rest

let largest blobs =
  List.fold_left
    (fun best b ->
      match best with Some cur when area cur >= area b -> best | _ -> Some b)
    None blobs

let sighting (e, strength) =
  let box : Switch.Native_box.fractions =
    {
      left = e.x0 /. frame_w;
      top = e.y0 /. frame_h;
      width = (e.x1 -. e.x0) /. frame_w;
      height = (e.y1 -. e.y0) /. frame_h;
    }
  in
  { x_offset = box.left +. (box.width *. half) -. half; box; strength }

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id search_box
    (Wire.Blob_find.params ~filters:bands ~min_area:min_blob_area ())

let candidate m =
  let blobs =
    List.filter (fun b -> not (on_ride b)) (Switch.Find_probe.read m id)
  in
  Option.map
    (fun seed ->
      let rest = List.filter (fun b -> b != seed) blobs in
      sighting (grown (extent seed, area seed) rest))
    (largest blobs)

let read m =
  Option.bind (candidate m) (fun s ->
      if s.strength >= min_strength && s.box.height >= min_height then Some s
      else None)

let shown m = Option.is_some (read m)
