(* A template scores its best zero-mean normalized cross-correlation over the
   window's bob offsets (1 is the same picture, at any brightness and
   contrast). *)
type guess = { national_dex : int; score : float; margin : float }
type reading = Empty | Species of guess | Unknown of guess option
type template = { dex : int; weights : float array }
type t = template array

(* A picture whose deviation is below this is flat: an empty glow. *)
let min_deviation = 1.

(* The thresholds, from 494 filled slots of the dex-sync layout's 29 boxes
   read against the living dex's 995 templates: the 473 right
   reads scored 0.54 at least (a shiny copy against a plain template), all
   but two 0.75 or more, and beat the runner-up species by 0.04 at least, all
   but two by 0.12 or more. The 19 wrong reads (regional forms, a gender's own
   icon, species with no template) scored 0.81 at most and beat the runner-up
   by 0.085 at most; those scoring 0.70 or more by 0.05 at most. *)
let min_score = 0.70
let min_margin = 0.10
let pixel_count = Box_icon.width * Box_icon.height

let floats bytes =
  Array.init (String.length bytes) (fun i -> float_of_int (Char.code bytes.[i]))

(* The icon's pixels less their mean, scaled to unit length. *)
let normalized bytes =
  let v = floats bytes in
  let n = float_of_int (Array.length v) in
  let mean = Array.fold_left ( +. ) 0. v /. n in
  let centred = Array.map (fun x -> x -. mean) v in
  let norm = sqrt (Array.fold_left (fun a x -> a +. (x *. x)) 0. centred) in
  if norm < min_deviation then None
  else Some (Array.map (fun x -> x /. norm) centred)

let prepared (tp : Icon_templates.t) =
  Option.map
    (fun weights -> { dex = tp.national_dex; weights })
    (normalized tp.icon)

let prepare templates = Array.of_list (List.filter_map prepared templates)
let size = Array.length
let offsets = (2 * Box_icon.bob) + 1

(* An offset's deviation: the length of its rows less their mean. *)
let deviation window dy =
  let first = dy * Box_icon.width in
  let sum = ref 0. and squares = ref 0. in
  for i = first to first + pixel_count - 1 do
    sum := !sum +. window.(i);
    squares := !squares +. (window.(i) *. window.(i))
  done;
  let n = float_of_int pixel_count in
  sqrt (Float.max 0. (!squares -. (!sum *. !sum /. n)))

let deviations window = Array.init offsets (deviation window)

(* The template's weights sum to 0, so the window's own mean drops out. *)
let dot weights window first =
  let acc = ref 0. in
  for i = 0 to pixel_count - 1 do
    acc := !acc +. (weights.(i) *. window.(first + i))
  done;
  !acc

let template_score window devs tp =
  let best = ref (-1.) in
  for dy = 0 to offsets - 1 do
    if devs.(dy) >= min_deviation then
      best :=
        Float.max !best
          (dot tp.weights window (dy * Box_icon.width) /. devs.(dy))
  done;
  !best

let ranked t window_bytes =
  let window = floats window_bytes in
  let devs = deviations window in
  let best = Hashtbl.create (Array.length t) in
  Array.iter
    (fun tp ->
      let s = template_score window devs tp in
      match Hashtbl.find_opt best tp.dex with
      | Some old when old >= s -> ()
      | Some _ | None -> Hashtbl.replace best tp.dex s)
    t;
  List.sort
    (fun (_, a) (_, b) -> Float.compare b a)
    (Hashtbl.fold (fun dex s acc -> (dex, s) :: acc) best [])

let guess t window =
  match ranked t window with
  | [] -> None
  | [ (national_dex, score) ] ->
      Some { national_dex; score; margin = score +. 1. }
  | (national_dex, score) :: (_, second) :: _ ->
      Some { national_dex; score; margin = score -. second }

let decide = function
  | Some g when g.score >= min_score && g.margin >= min_margin -> Species g
  | g -> Unknown g

let read t m slot =
  if Box_view.empty m slot then Empty
  else
    match Box_icon.window m slot with
    | Some window -> decide (guess t window)
    | None -> Unknown None

let unless_misplaced living m species slot =
  match (species slot, read living m (Icon_templates.slot_of_number slot)) with
  | Some n, Species g when g.national_dex <> n -> None
  | expected, (Species _ | Unknown _ | Empty) -> expected

let guess_to_string g =
  Printf.sprintf "#%04d %.3f, +%.3f" g.national_dex g.score g.margin

let reading_to_string = function
  | Empty -> "empty"
  | Species g -> guess_to_string g
  | Unknown None -> "unknown"
  | Unknown (Some g) -> Printf.sprintf "unknown (%s)" (guess_to_string g)
