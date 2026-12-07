open Switch.Ink_blobs

type glyph = { pts : (int * int) list; box : extent }

type limits = {
  max_close : int;
  share_of_tallest : float;
  min_share : float;
  min_height : int;
  glyphs : int;
  slash_lean : float;
  one_aspect : float;
  one_share : float;
  segment_on : float;
  segment_off : float;
}

let limits =
  {
    max_close = 4;
    share_of_tallest = 0.6;
    min_share = 0.8;
    min_height = 12;
    glyphs = 5;
    slash_lean = 0.12;
    one_aspect = 0.2;
    one_share = 0.6;
    segment_on = 0.4;
    segment_off = 0.22;
  }

let height g = g.box.y1 - g.box.y0 + 1
let share a b = float_of_int a /. float_of_int b

(* The glyphs left to right, or [None] when they are not five of a digit's
   height clear of the edges. *)
let glyphs (m : Wooloo_board_ink.mask) =
  let all =
    components ~w:m.w ~h:m.h
      ~want:(fun x y -> m.on.((y * m.w) + x))
      ~steps:neighbours8
    |> List.map (fun pts -> { pts; box = extent pts })
  in
  let tallest = List.fold_left (fun t g -> max t (height g)) 0 all in
  let tall =
    List.filter
      (fun g -> share (height g) tallest >= limits.share_of_tallest)
      all
  in
  let fits g =
    share (height g) tallest >= limits.min_share
    && height g >= limits.min_height
    && g.box.x0 > 0 && g.box.y0 > 0
    && g.box.x1 < m.w - 1
    && g.box.y1 < m.h - 1
  in
  if List.length tall = limits.glyphs && List.for_all fits tall then
    Some (List.sort (fun a b -> compare a.box.x0 b.box.x0) tall)
  else None

(* The glyph's columns sheared by [s]: each pixel moves [s] times its height
   above the glyph's bottom row. *)
let sheared g s (x, y) = float_of_int x +. (s *. float_of_int (y - g.box.y1))

let width_at g s =
  let xs = List.map (sheared g s) g.pts in
  List.fold_left Float.max Float.neg_infinity xs
  -. List.fold_left Float.min Float.infinity xs

let shear_step = 0.025
let shear_steps = 24

let slant g =
  List.init
    ((2 * shear_steps) + 1)
    (fun i -> float_of_int (i - shear_steps) *. shear_step)
  |> List.fold_left
       (fun (best, w) s ->
         let ws = width_at g s in
         if ws < w then (s, ws) else (best, w))
       (0., Float.infinity)
  |> fst

let median l =
  let a = Array.of_list (List.sort compare l) in
  let n = Array.length a in
  if n mod 2 = 1 then a.(n / 2) else (a.((n / 2) - 1) +. a.(n / 2)) /. 2.

type band = { from : float; until : float }

let left = { from = 0.; until = 0.3 }
let centre = { from = 0.25; until = 0.75 }
let right = { from = 0.7; until = 1. }
let top = { from = 0.; until = 0.15 }
let upper = { from = 0.2; until = 0.4 }
let middle = { from = 0.42; until = 0.58 }
let lower = { from = 0.6; until = 0.8 }
let bottom = { from = 0.85; until = 1. }

(* Segments a to g: top, upper right, lower right, bottom, lower left, upper
   left, middle. *)
let segments =
  [
    (centre, top);
    (right, upper);
    (right, lower);
    (centre, bottom);
    (left, lower);
    (left, upper);
    (centre, middle);
  ]

(* Each digit's lit segments, a to g, as "abcdefg" with a dash for a segment
   off. *)
let faces =
  [
    ("abcdef-", 0);
    ("ab-de-g", 2);
    ("abcd--g", 3);
    ("-bc--fg", 4);
    ("a-cd-fg", 5);
    ("a-cdefg", 6);
    ("abc----", 7);
    ("abc--f-", 7);
    ("abcdefg", 8);
    ("abcd-fg", 9);
    ("abc--fg", 9);
  ]

let letters = "abcdefg"

let segment_share g s ~min_x ~width (across, down) =
  let h = float_of_int (height g) in
  let lit =
    List.length
      (List.filter
         (fun (x, y) ->
           let u = (sheared g s (x, y) -. min_x) /. width
           and v = (float_of_int (y - g.box.y0) +. 0.5) /. h in
           u >= across.from && u < across.until && v >= down.from
           && v < down.until)
         g.pts)
  in
  float_of_int lit
  /. ((across.until -. across.from) *. width *. ((down.until -. down.from) *. h))

let lit_segments g s ~min_x ~width =
  let marks =
    List.mapi
      (fun i seg ->
        let v = segment_share g s ~min_x ~width seg in
        if v >= limits.segment_on then Some letters.[i]
        else if v <= limits.segment_off then Some '-'
        else None)
      segments
  in
  if List.mem None marks then None
  else Some (String.of_seq (List.to_seq (List.filter_map Fun.id marks)))

(* The glyph's left edge and width, sheared by [s]. *)
let span s g =
  let xs = List.map (sheared g s) g.pts in
  let min_x = List.fold_left Float.min Float.infinity xs in
  (min_x, List.fold_left Float.max Float.neg_infinity xs -. min_x +. 1.)

(* Sheared upright, a 1 is much narrower than the other digits (a stem with a
   short flag); any other digit reads by its lit segments, and a segment neither
   clearly lit nor dark reads none. The face's 7 lights the upper left segment
   (a short stroke down from its top left), and its 9 may lack its bottom. *)
let digit s ~widest g =
  let min_x, width = span s g in
  if
    width /. float_of_int (height g) <= limits.one_aspect
    && width <= limits.one_share *. widest
  then Some 1
  else
    Option.bind (lit_segments g s ~min_x ~width) (fun face ->
        List.assoc_opt face faces)

let base = 10

let both_numbers s digits =
  let widest =
    List.fold_left (fun w g -> Float.max w (snd (span s g))) 0. digits
  in
  match List.map (digit s ~widest) digits with
  | [ Some a; Some b; Some c; Some d ] -> Some ((a * base) + b, (c * base) + d)
  | _ -> None

(* The glyphs are the five tallest blobs; the middle one is the slash when it
   leans clearly more than the four digits around it. *)
let read_glyphs = function
  | [ a; b; slash; c; d ] ->
      let s = median (List.map slant [ a; b; c; d ]) in
      if slant slash -. s < limits.slash_lean then None
      else both_numbers s [ a; b; c; d ]
  | _ -> None

(* Up close the face's dots stand apart: close the ink with a growing square
   until it reads. *)
let numbers ink =
  List.init (limits.max_close + 1) Fun.id
  |> List.find_map (fun r ->
         Option.bind (glyphs (Wooloo_board_ink.closed ink r)) read_glyphs)
