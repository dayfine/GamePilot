let id = "sv.orthworm_in_sight"

let search_box =
  Switch.Native_box.of_fractions
    { left = 0.30; top = 0.10; width = 0.40; height = 0.36 }

(* Orthworm's body is pink-red: red 52 to 146 over green at the 1st and 95th
   percentiles of its pixels on the console's frames (lit by sun or not), its
   blue from 12 under green to 32 over. Sunlit sand and rock are nearly as red
   but their red sits only 15 to 25 over green and their blue 20 to 46 under
   it, which one box over red, green and blue cannot tell apart. So ten
   ranges, each a mask of its own, slice green 30 wide in steps of 15 from 20;
   in each, red starts 30 over the slice's top green and blue 30 under it.
   Orthworm's pixels fall in several slices (and its blob splits between them);
   sand's never do. *)
let slice_width = 30
let slice_step = 15
let first_green = 20
let slices = 10
let red_over_green = 30
let blue_under_green = 30
let blue_span = 120
let channel_max = 255

let slice i : Wire.Blob_find.filter =
  let g = first_green + (i * slice_step) in
  let top = g + slice_width in
  {
    low = (min channel_max (top + red_over_green), g, top - blue_under_green);
    high = (channel_max, top, min channel_max (top + blue_span));
  }

let bands = List.init slices slice

(* At 1080p. Orthworm's largest blob, at night and in sunlight, is 0.0026 to
   0.0049 of the frame under every shift; on the missed chases and sunlit sand
   no blob reaches 0.00015. The limit, 0.001 (2000 pixels), sits 2.6 times
   under the one and over 6 times over the other. *)
let min_area = 2000.

(* A body blob is a solid curve: Orthworm's largest blob fills 0.35 or more
   of its box, shifts included. Only a thin line (a fence, a rain streak
   joined to something pink) fills less than 0.2. *)
let min_fill = 0.2

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id search_box
    (Wire.Blob_find.params ~filters:bands ~min_area ())

let frame_w = float_of_int Switch.Native_box.frame_width
let frame_h = float_of_int Switch.Native_box.frame_height
let half = 0.5
let area (b : Wire.Blob_find.blob) = b.w *. b.h *. b.fill

let centre (b : Wire.Blob_find.blob) =
  ((b.x +. (b.w *. half)) /. frame_w, (b.y +. (b.h *. half)) /. frame_h)

let read m =
  List.fold_left
    (fun best (b : Wire.Blob_find.blob) ->
      if b.fill < min_fill then best
      else
        match best with Some cur when area cur >= area b -> best | _ -> Some b)
    None
    (Switch.Find_probe.read m id)
  |> Option.map centre

let shown m = Option.is_some (read m)
