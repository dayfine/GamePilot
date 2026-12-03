type box = { x : float; y : float; w : float; h : float }

let probe_id = "sv.olive"
let half = 0.5
let center b = (b.x +. (b.w *. half), b.y +. (b.h *. half))
let search_top = 0.30
let search_height = 0.40

let search_box =
  Switch.Native_box.of_fractions
    { left = 0.; top = search_top; width = 1.; height = search_height }

(* Four green RGB bands where G exceeds R and B while keeping B <= 75 so the
   teal-green ramp camo and fence posts (R~25, G~122, B~105) never match.
   Covers deep-night, dusk/shade, midday, and bright-sun lime-green lighting. *)
let green_bands =
  List.map Switch.Find_probe.filter
    [
      { min = 0xff0a3200; max = 0xff2a5f34 };
      { min = 0xff194b00; max = 0xff4b8c44 };
      { min = 0xff2d7300; max = 0xff6ec84b };
      { min = 0xff50a000; max = 0xffd7ff4b };
    ]

let min_olive_area = 1000.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:green_bands ~min_area:min_olive_area ())

let min_aspect = 0.35
let max_aspect = 3.0
let min_fill = 0.25

let is_olive (b : Wire.Blob_find.blob) =
  b.h > 0.
  &&
  let aspect = b.w /. b.h in
  aspect >= min_aspect && aspect <= max_aspect && b.fill >= min_fill

let frame_w = float_of_int Switch.Native_box.frame_width
let frame_h = float_of_int Switch.Native_box.frame_height

let box_of_blob (b : Wire.Blob_find.blob) =
  {
    x = b.x /. frame_w;
    y = b.y /. frame_h;
    w = b.w /. frame_w;
    h = b.h /. frame_h;
  }

let area (b : Wire.Blob_find.blob) = b.w *. b.h

let read m =
  List.fold_left
    (fun best (b : Wire.Blob_find.blob) ->
      if not (is_olive b) then best
      else
        match best with Some cur when area cur >= area b -> best | _ -> Some b)
    None
    (Switch.Find_probe.read m probe_id)
  |> Option.map box_of_blob
