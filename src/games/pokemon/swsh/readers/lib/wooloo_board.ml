type count = { herded : int; total : int }

let pen_total = 20
let probe_id = "swsh.wooloo_board"

let whole_frame : Switch.Native_box.t =
  {
    x = 0;
    y = 0;
    w = Switch.Native_box.frame_width;
    h = Switch.Native_box.frame_height;
  }

(* The unlit panel reads about 20/5/0 near and 28/6/3 far. *)
let dark_red =
  [ Switch.Find_probe.filter { min = 0xff000000; max = 0xff502828 } ]

let min_area = 300.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~filters:dark_red ~min_area ())

type candidate = { box : Switch.Native_box.t; blob : Wooloo_board_ink.area }

type limits = {
  most : int;
  max_side : float;
  min_aspect : float;
  min_fill : float;
  grow : float;
  grow_px : int;
}

(* The four largest dark blobs at least 0.8 as wide as tall (the panel beside
   the player, seen end on, is about square), at most 700 px each way (shadows
   are larger) and filling 0.2 of their box; each grown by 15% and 4 px for its
   grey probe. *)
let limits =
  {
    most = 4;
    max_side = 700.;
    min_aspect = 0.8;
    min_fill = 0.2;
    grow = 0.15;
    grow_px = 4;
  }

let candidate (b : Wire.Blob_find.blob) =
  let x = int_of_float b.x and y = int_of_float b.y in
  let w = int_of_float b.w and h = int_of_float b.h in
  let grow n = int_of_float (limits.grow *. float_of_int n) + limits.grow_px in
  let x0 = max 0 (x - grow w) and y0 = max 0 (y - grow h) in
  let x1 = min Switch.Native_box.frame_width (x + w + grow w)
  and y1 = min Switch.Native_box.frame_height (y + h + grow h) in
  {
    box = { x = x0; y = y0; w = x1 - x0; h = y1 - y0 };
    blob =
      {
        left = x - x0;
        top = y - y0;
        right = x - x0 + w - 1;
        bottom = y - y0 + h - 1;
      };
  }

let candidates m =
  Switch.Find_probe.read m probe_id
  |> List.filter (fun (b : Wire.Blob_find.blob) ->
         b.w >= limits.min_aspect *. b.h
         && b.fill >= limits.min_fill
         && Float.max b.w b.h <= limits.max_side)
  |> List.sort (fun (a : Wire.Blob_find.blob) b ->
         compare (b.w *. b.h *. b.fill) (a.w *. a.h *. a.fill))
  |> List.filteri (fun i _ -> i < limits.most)
  |> List.map candidate

let gray_id i = Printf.sprintf "swsh.wooloo_board.gray.%d" i

let gray_probe ~picture i c =
  Switch.Native_box.probe_box ~picture c.box
  |> Option.map (fun box ->
         Wire.gray_pixels_probe ~id:(gray_id i) ~box ~delivery:Every)

let gray_probes ~picture cs =
  List.filter_map Fun.id (List.mapi (gray_probe ~picture) cs)

let count_of gray c =
  Option.bind
    (Wooloo_board_ink.ink gray ~blob:c.blob)
    Wooloo_board_digits.numbers
  |> Option.map (fun (herded, total) -> { herded; total })

let gray m i : Wooloo_board_ink.gray option =
  match Effects.probe m (gray_id i) with
  | Some (Wire.Gray_pixels { width; height; pixels })
    when width > 0 && height > 0 && String.length pixels = width * height ->
      Some { width; height; pixels }
  | _ -> None

(* The candidates that read must agree, on a total of 20 and a count of at
   most 20. *)
let read m cs =
  let counts =
    List.concat
      (List.mapi
         (fun i c ->
           Option.to_list (Option.bind (gray m i) (fun g -> count_of g c)))
         cs)
  in
  match counts with
  | first :: rest
    when List.for_all (( = ) first) rest
         && first.total = pen_total && first.herded <= pen_total ->
      Some first
  | _ -> None
