type t = float array

let probe_id i = "sv.grass_ahead." ^ string_of_int i
let boxes = 20
let box_width = Switch.Native_box.frame_width / boxes
let top_row = 529
let rows = 153

(* A smaller patch of the colour is noise. *)
let least_area = 27.

let probes ~picture =
  let params =
    Wire.Blob_find.params ~hsv:true
      ~filters:[ Grass_edge.grass_colours ]
      ~min_area:least_area ()
  in
  let box i : Switch.Native_box.t =
    { x = i * box_width; y = top_row; w = box_width; h = rows }
  in
  List.concat
    (List.init boxes (fun i ->
         Switch.Find_probe.probe ~picture ~id:(probe_id i) (box i) params))

let share blobs =
  let pixels (b : Wire.Blob_find.blob) = b.fill *. b.w *. b.h in
  List.fold_left (fun sum b -> sum +. pixels b) 0. blobs
  /. float_of_int (box_width * rows)

let read m =
  let box i =
    match Effects.probe m (probe_id i) with
    | Some (Wire.Find { blobs }) -> Some (share blobs)
    | _ -> None
  in
  let shares = List.filter_map box (List.init boxes Fun.id) in
  if List.length shares = boxes then Some (Array.of_list shares) else None

(* Of the picture's width, to each side of the direction asked for. *)
let half_width = 0.08
let half_turn = 180.

let toward t degrees =
  let across =
    0.5
    +. Sv_rules.Camera_focal.widths
       *. Float.tan (degrees *. Float.pi /. half_turn)
  in
  let first = (across -. half_width) *. float_of_int boxes in
  let last = (across +. half_width) *. float_of_int boxes in
  let covered i =
    let left = float_of_int i in
    Float.max 0. (Float.min last (left +. 1.) -. Float.max first left)
  in
  let sum f = Array.fold_left ( +. ) 0. (Array.mapi f t) in
  let seen = sum (fun i _ -> covered i) in
  if seen < 0.5 *. (last -. first) then None
  else Some (sum (fun i share -> covered i *. share) /. seen)
