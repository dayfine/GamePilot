module F = Frame_box

type templates = {
  slash : Effects.template_hash;
  digits : (int * Effects.template_hash) list;
}

let base = 10
let all_digits = List.init base Fun.id
let complete t = List.for_all (fun d -> List.mem_assoc d t.digits) all_digits

(* The counter. *)
type counter_geom = {
  first_cell : int;
  advance : int;
  slash_step : int;
  full_slash_x : int;
  slash_tolerance : float;
  max_digits : int;
  window_margin : int;
  window_width : int;
  ink_max : int;
}

let ctr =
  {
    first_cell = 155;
    advance = 17;
    slash_step = 4;
    full_slash_x = 204;
    slash_tolerance = 1.5;
    max_digits = 3;
    window_margin = 6;
    window_width = 26;
    ink_max = 170;
  }

let slash_id = "home.box.slash"
let counter : F.t = { x = 150; y = 780; w = 150; h = 34 }

(* A digit window: the [pos]th digit (0 the leftmost) of a [len]-digit number,
   or [pos] -1, the guard: the cell left of its first digit, blank paper. *)
type window_at = { len : int; pos : int }

let guard_pos = -1

(* A digit fewer: the slash [slash_step] left, the digits the rest right. *)
let cell_x w =
  ctr.first_cell
  + ((ctr.advance - ctr.slash_step) * (ctr.max_digits - w.len))
  + (ctr.advance * w.pos)

let slash_x len = ctr.full_slash_x - (ctr.slash_step * (ctr.max_digits - len))
let lengths = List.init ctr.max_digits (fun i -> i + 1)
let digit_windows len = List.init len (fun pos -> { len; pos })

(* The layout's guard (none for the longest number), then its digits. *)
let layout len =
  if len = ctr.max_digits then digit_windows len
  else { len; pos = guard_pos } :: digit_windows len

let digit_box w : F.t =
  { x = cell_x w - ctr.window_margin; y = 780; w = ctr.window_width; h = 34 }

let digit_id w d =
  if w.pos = guard_pos then Printf.sprintf "home.box.len%d.guard.%d" w.len d
  else Printf.sprintf "home.box.len%d.digit%d.%d" w.len w.pos d

let ink : Wire.color_range =
  { min = (0, 0, 0); max = (ctr.ink_max, ctr.ink_max, ctr.ink_max) }

let window_probes t w =
  List.map
    (fun (d, h) -> F.template_probe ~ink (digit_id w d) (digit_box w) h)
    t.digits

let probes t =
  F.template_probe ~ink slash_id counter t.slash
  :: List.concat_map (window_probes t) (List.concat_map layout lengths)

(* Slash <= 0.020 on boxes, >= 0.273 elsewhere; matching digit <= 0.038,
   next best >= 0.102. *)
let max_slash_score = 0.1
let max_digit_score = 0.08
let min_blank_score = 0.15

let shown m =
  Option.fold ~none:false
    ~some:(fun (score, _) -> score <= max_slash_score)
    (F.score m slash_id)

(* The best digit in window [w]: the lowest score, with it. *)
let best_digit m w =
  List.fold_left
    (fun best d ->
      match (F.score m (digit_id w d), best) with
      | Some (score, _), Some (_, top) when score >= top -> best
      | Some (score, _), _ -> Some (d, score)
      | None, _ -> best)
    None all_digits

(* What a digit window shows: a digit, nothing (blank paper), or neither for
   sure. *)
type window = Digit of int | Blank | Unread

let window m w =
  match best_digit m w with
  | Some (d, score) when score <= max_digit_score -> Digit d
  | Some (_, score) when score >= min_blank_score -> Blank
  | Some _ | None -> Unread

(* The number's length the slash's place says. *)
let length m =
  let at x len =
    Float.abs (x -. float_of_int (slash_x len)) <= ctr.slash_tolerance
  in
  match F.score m slash_id with
  | Some (score, x) when score <= max_slash_score ->
      List.find_opt (at x) lengths
  | Some _ | None -> None

let digits_value windows =
  List.fold_left
    (fun value w ->
      match (value, w) with
      | Some v, Digit d -> Some ((v * base) + d)
      | Some _, (Blank | Unread) | None, _ -> None)
    (Some 0) windows

let read_layout m len =
  if len = ctr.max_digits || window m { len; pos = guard_pos } = Blank then
    digits_value (List.map (window m) (digit_windows len))
  else None

let number m = Option.bind (length m) (read_layout m)

let counter_to_string m =
  let window w =
    (if w.pos = guard_pos then "guard " else "")
    ^ Option.fold ~none:"-"
        ~some:(fun (d, score) -> Printf.sprintf "%d (%.3f)" d score)
        (best_digit m w)
  in
  let layout_text len =
    Printf.sprintf "%d: %s" len
      (String.concat ", " (List.map window (layout len)))
  in
  Printf.sprintf "slash %s; %s"
    (Option.fold ~none:"-"
       ~some:(fun (score, x) -> Printf.sprintf "%.3f at x %.0f" score x)
       (F.score m slash_id))
    (String.concat "; " (List.map layout_text (List.rev lengths)))
