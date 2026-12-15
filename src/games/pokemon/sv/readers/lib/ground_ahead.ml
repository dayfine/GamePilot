type t = { near : float array; far : float array }

let columns = 5

(* The player stands at about (987, 684) under the top pitch; the party trails
   below. A column is about 0.7 s of running wide in the near row. *)
let player_x = 987
let column_w = 220
let near_top = 430
let near_h = 210
let far_top = 180
let far_h = 250
let half = 2

(* OpenCV's 8-bit HSV, each end 0xffHHSSVV. Ground is hue 45 to 82 with
   saturation 12 and value 60 or more (lit grass and its pale patches), or hue
   45 to 100 with saturation 100 and value 35 or more (grass in a tree's
   shade). A rock is bluer or greyer. These ranges are everything else. *)
let not_grass =
  List.map Switch.Find_probe.filter
    [
      { min = 0xff000000; max = 0xff2cffff };
      { min = 0xff650000; max = 0xffb3ffff };
      { min = 0xff2d0000; max = 0xff520bff };
      { min = 0xff2d0c00; max = 0xff52ff22 };
      { min = 0xff2d0c23; max = 0xff52633b };
      { min = 0xff530000; max = 0xff6463ff };
      { min = 0xff536400; max = 0xff64ff22 };
    ]

(* A flower or a glint is smaller than this. *)
let min_area = 300.

let cell ~top ~h c : Switch.Native_box.t =
  {
    x = player_x - (column_w / half) + ((c - (columns / half)) * column_w);
    y = top;
    w = column_w;
    h;
  }

let id row c = Printf.sprintf "sv.ground_ahead.%s.%d" row c

let cells =
  List.concat_map
    (fun (row, top, h) ->
      List.init columns (fun c -> (id row c, cell ~top ~h c)))
    [ ("near", near_top, near_h); ("far", far_top, far_h) ]

let probes ~picture =
  List.concat_map
    (fun (id, box) ->
      Switch.Find_probe.probe ~picture ~id box
        (Wire.Blob_find.params ~hsv:true ~filters:not_grass ~min_area ()))
    cells

let share m ~row ~h c =
  let pixels =
    List.fold_left
      (fun a (b : Wire.Blob_find.blob) -> a +. (b.fill *. b.w *. b.h))
      0.
      (Switch.Find_probe.read m (id row c))
  in
  Float.min 1. (pixels /. float_of_int (column_w * h))

let read m =
  {
    near = Array.init columns (share m ~row:"near" ~h:near_h);
    far = Array.init columns (share m ~row:"far" ~h:far_h);
  }
