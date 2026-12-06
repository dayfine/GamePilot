let probe_id = "swsh.onix"
let band_top = 0.25
let band_height = 0.65

let search_box =
  Switch.Native_box.of_fractions
    { left = 0.; top = band_top; width = 1.; height = band_height }

(* Mid grey: the Onix's rocks in daylight read 103 to 170 in every channel. *)
let grey = [ Switch.Find_probe.filter { min = 0xff6e6e6e; max = 0xffa0a0a0 } ]
let min_area = 1500.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:grey ~min_area ())

let frame_w = float_of_int Switch.Native_box.frame_width
let frame_h = float_of_int Switch.Native_box.frame_height
let half = 0.5

(* The player's grey cardigan, in the middle of the lower screen. *)
let player_left = 0.42
let player_right = 0.58
let player_top = 0.45

let is_player (b : Wire.Blob_find.blob) =
  let cx = (b.x +. (b.w *. half)) /. frame_w
  and cy = (b.y +. (b.h *. half)) /. frame_h in
  cx > player_left && cx < player_right && cy > player_top

let area (b : Wire.Blob_find.blob) = b.w *. b.h *. b.fill

let center_x m =
  List.fold_left
    (fun best (b : Wire.Blob_find.blob) ->
      if is_player b then best
      else
        match best with
        | Some (cur : Wire.Blob_find.blob) when area cur >= area b -> best
        | _ -> Some b)
    None
    (Switch.Find_probe.read m probe_id)
  |> Option.map (fun (b : Wire.Blob_find.blob) ->
         (b.x +. (b.w *. half)) /. frame_w)
