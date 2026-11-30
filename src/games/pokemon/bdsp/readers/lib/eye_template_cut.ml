module EBF = Eye_blink_frames
module ECM = Eye_change_maps

type cut = {
  x : int;
  y : int;
  template : Gray_image.t;
  open_score : float;
  closed_score : float;
  rolls : float list;
}

let min_open_score = 0.9
let min_dip = 0.15

(* At 1080p: the eye opening is about 18x20 game pixels; 20x22 gives it a
   border; 26 and 30 rows take in the lid's edge and the brow above it. *)
let eye_width = 18
let wide_width = 20
let eye_height = 20
let wide_height = 22
let lid_height = 26
let brow_height = 30

let sizes =
  [
    (eye_width, eye_height);
    (wide_width, wide_height);
    (eye_width, lid_height);
    (eye_width, brow_height);
  ]

type settings = {
  quiet_ms : float;  (** open frames are at least this far from a blink *)
  max_noise_frames : int;  (** open change maps averaged *)
  max_open_frames : int;  (** open frames scored *)
  reach : int;  (** pixels searched around a candidate *)
  open_percentile : float;
}

let settings =
  {
    quiet_ms = 300.;
    max_noise_frames = 60;
    max_open_frames = 100;
    reach = 6;
    open_percentile = 0.1;
  }

let t_ms capture i = (ECM.frame capture i).t_ms

let is_quiet capture (found : EBF.found) i =
  let t = t_ms capture i in
  List.for_all
    (fun (r : EBF.run) ->
      t < t_ms capture r.first -. settings.quiet_ms
      || t > t_ms capture r.last +. settings.quiet_ms)
    found.runs

(* At most [n] of the indices, evenly spread. *)
let spread n indices =
  let a = Array.of_list indices in
  let len = Array.length a in
  if len <= n then indices else List.init n (fun k -> a.(k * len / n))

let quiet_frames capture found =
  List.init (ECM.length capture) Fun.id |> List.filter (is_quiet capture found)

(* The open frame the template is cut from: the last quiet one before the first
   blink, else the first quiet one. *)
let open_frame found quiet =
  match found.EBF.runs with
  | [] -> None
  | first :: _ -> (
      match List.filter (fun i -> i < first.first) quiet |> List.rev with
      | i :: _ -> Some i
      | [] -> List.nth_opt quiet 0)

let score_on capture template (x, y) i =
  Gray_image.best_ncc (ECM.frame capture i).image ~template ~x ~y
    ~reach:settings.reach
  |> Option.map (fun (p : Gray_image.placement) -> p.score)
  |> Option.value ~default:(-1.)

let percentile p values =
  let a = Array.of_list values in
  Array.sort Float.compare a;
  let n = Array.length a in
  if n = 0 then -1. else a.(min (n - 1) (int_of_float (p *. float_of_int n)))

let lowest = List.fold_left Float.min 1.
let median_percentile = 0.5

type scored = { cut : cut; open_median : float }

(* The lowest score over a blink's frames. *)
let dip_of at (r : EBF.run) =
  lowest (List.init (r.last - r.first + 1) (fun k -> at (r.first + k)))

(* The shallower of the two deepest dips: the change maps' blinks may hold
   other changes, the template need dip on two of them only. *)
let deep_enough dips =
  match List.sort Float.compare dips with _ :: d :: _ | [ d ] -> d | [] -> 1.

let scored_cut frames (found : EBF.found) ~opens (x, y) template =
  let at = score_on frames template (x, y) in
  let open_scores = List.map at opens in
  let closed_score = deep_enough (List.map (dip_of at) found.runs) in
  let open_score = percentile settings.open_percentile open_scores in
  {
    cut = { x; y; template; open_score; closed_score; rolls = found.rolls };
    open_median = percentile median_percentile open_scores;
  }

let score frames found ~source ~opens (x, y, w, h) =
  Gray_image.crop (ECM.frame frames source).image ~x ~y ~w ~h
  |> Option.map (scored_cut frames found ~opens (x, y))

let dip s = (s.open_median -. s.cut.closed_score) /. s.open_median

let passes s =
  s.cut.open_score >= min_open_score && s.open_median > 0. && dip s >= min_dip

let margin s = s.cut.open_score -. s.cut.closed_score

let describe s =
  Printf.sprintf "%dx%d at (%d, %d): open %.3f, closed %.3f"
    s.cut.template.width s.cut.template.height s.cut.x s.cut.y s.cut.open_score
    s.cut.closed_score

let wider_margin b s =
  match b with Some b when margin b >= margin s -> Some b | _ -> Some s

let percent = 100.

let refusal scored =
  match List.fold_left wider_margin None scored with
  | Some s ->
      Printf.sprintf
        "no eye window scores %.2f open and dips %.0f%% on two blinks (best %s)"
        min_open_score (min_dip *. percent) (describe s)
  | None -> "no eye window fits the frames"

(* The cut, its blinks the template's own over every frame (its score below
   the open frames' median by [min_dip]; the change maps miss the first half of
   a double blink, the frames after it shut too), when they fall on the tick. *)
let on_tick frames s =
  let at = score_on frames s.cut.template (s.cut.x, s.cut.y) in
  let limit = s.open_median *. (1. -. min_dip) in
  let found =
    EBF.blinks frames (Array.init (ECM.length frames) (fun i -> at i < limit))
  in
  let shallowest =
    List.fold_left Float.max (-1.) (List.map (dip_of at) found.runs)
  in
  Result.map
    (fun () -> { s.cut with rolls = found.rolls; closed_score = shallowest })
    (EBF.check_rolls found)

(* The first window that scores and whose blinks fall on the tick; else why
   the best one did not. *)
let pick frames scored =
  let rec go first_refusal = function
    | [] -> Error (Option.value first_refusal ~default:(refusal scored))
    | s :: rest when passes s -> (
        match on_tick frames s with
        | Ok c -> Ok c
        | Error e -> go (Some (Option.value first_refusal ~default:e)) rest)
    | _ :: rest -> go first_refusal rest
  in
  go None scored

let candidates frames found ~source ~quiet =
  Eye_cut_windows.candidates frames found ~source
    ~noise:(spread settings.max_noise_frames quiet)
    ~reach:settings.reach sizes

let cut_checked frames found =
  let quiet = quiet_frames frames found in
  match open_frame found quiet with
  | None -> Error "no open frame before the first blink"
  | Some source ->
      let opens = spread settings.max_open_frames quiet in
      candidates frames found ~source ~quiet
      |> List.filter_map (score frames found ~source ~opens)
      |> pick frames

(* Two rolls to cut on; whether they fall on the tick is the template's to
   say. *)
let cut_blinks frames (found : EBF.found) =
  if ECM.length frames = 0 then Error "no frames"
  else if List.length found.rolls < EBF.min_rolls then
    Result.bind (EBF.check_rolls found) (fun () -> Error "too few blinks")
  else cut_checked frames found

let cut frames = cut_blinks frames (EBF.find frames)
