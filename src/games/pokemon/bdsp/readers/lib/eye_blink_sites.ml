module EBF = Eye_blink_frames
module ECM = Eye_change_maps
module Cut = Eye_template_cut

type site = { x : int; y : int; w : int; h : int; rolls : float list }

(* The capture the hand-measured eye boxes were grown to at 1080p (0.046 x
   0.080 of the frame): both eyes, a few pixels of sway and the brow. *)
let width = 89
let height = 87

type settings = {
  spot_side : int;  (** the iris at 1080p, as {!Eye_blink_frames.find}'s *)
  spots_per_frame : int;
  spot_apart : int;  (** pixels between two spots of one frame *)
  join_x : int;  (** a spot joins a group whose first spot is this close *)
  join_y : int;
  max_sites : int;
}

let settings =
  {
    spot_side = 12;
    spots_per_frame = 3;
    spot_apart = 24;
    join_x = width / 2;
    join_y = height / 2;
    max_sites = 3;
  }

let fits frames =
  ECM.length frames = 0
  ||
  let image = (ECM.frame frames 0).image in
  image.width <= width && image.height <= height

type group = {
  cx : float;  (** the first (largest) spot's centre *)
  cy : float;
  members : (int * EBF.spot) list;  (** frame, spot *)
}

let centre (s : EBF.spot) =
  let half = float_of_int settings.spot_side /. 2. in
  (float_of_int s.x +. half, float_of_int s.y +. half)

let joins g s =
  let x, y = centre s in
  Float.abs (x -. g.cx) <= float_of_int settings.join_x
  && Float.abs (y -. g.cy) <= float_of_int settings.join_y

let rec place member = function
  | [] ->
      let cx, cy = centre (snd member) in
      [ { cx; cy; members = [ member ] } ]
  | g :: rest when joins g (snd member) ->
      { g with members = member :: g.members } :: rest
  | g :: rest -> g :: place member rest

let largest = function (s : EBF.spot) :: _ -> s.change | [] -> 0.

(* Frame [i]'s spots above [limit]. *)
let passing limit i spots =
  List.filter_map
    (fun (s : EBF.spot) -> if s.change > limit then Some (i, s) else None)
    spots

(* Every frame's spots that pass the closed-frame threshold, largest first. *)
let closed_spots spots =
  let limit = EBF.closed_threshold (Array.map largest spots) in
  Array.to_list spots
  |> List.mapi (passing limit)
  |> List.concat
  |> List.stable_sort (fun (_, (a : EBF.spot)) (_, (b : EBF.spot)) ->
         Float.compare b.change a.change)

let total g =
  List.fold_left (fun t (_, (s : EBF.spot)) -> t +. s.change) 0. g.members

(* The group's centre, each spot weighted by its change. *)
let weighted_centre g =
  let sx, sy =
    List.fold_left
      (fun (sx, sy) (_, (s : EBF.spot)) ->
        let x, y = centre s in
        (sx +. (s.change *. x), sy +. (s.change *. y)))
      (0., 0.) g.members
  in
  (sx /. total g, sy /. total g)

(* The [n]-pixel window centred on [c], inside [size]. *)
let around c n size =
  let start = int_of_float (Float.round (c -. (float_of_int n /. 2.))) in
  max 0 (min (size - n) start)

let site_of capture g =
  let image = (ECM.frame capture 0).image in
  let closed = Array.make (ECM.length capture) false in
  List.iter (fun (i, _) -> closed.(i) <- true) g.members;
  let cx, cy = weighted_centre g in
  let w = min width image.width and h = min height image.height in
  ( {
      x = around cx w image.width;
      y = around cy h image.height;
      w;
      h;
      rolls = (EBF.blinks capture closed).rolls;
    },
    total g )

let better (a, ta) (b, tb) =
  match Int.compare (List.length b.rolls) (List.length a.rolls) with
  | 0 -> Float.compare tb ta
  | c -> c

let find capture =
  if ECM.length capture = 0 then []
  else
    EBF.spots ~side:settings.spot_side ~count:settings.spots_per_frame
      ~apart:settings.spot_apart capture
    |> closed_spots
    |> List.fold_left (fun groups m -> place m groups) []
    |> List.map (site_of capture)
    |> List.stable_sort better
    |> List.filteri (fun k _ -> k < settings.max_sites)
    |> List.map fst

let rolls_seen capture =
  if fits capture then List.length (EBF.find capture).rolls
  else match find capture with site :: _ -> List.length site.rolls | [] -> 0

let crop capture site =
  List.init (ECM.length capture) (ECM.frame capture)
  |> List.filter_map (fun (f : ECM.frame) ->
         Gray_image.crop f.image ~x:site.x ~y:site.y ~w:site.w ~h:site.h
         |> Option.map (fun image -> { f with image }))
  |> Array.of_list |> ECM.of_frames

let cut_at capture site =
  Cut.cut (crop capture site)
  |> Result.map (fun (c : Cut.cut) ->
         { c with x = c.x + site.x; y = c.y + site.y })
  |> Result.map_error (Printf.sprintf "at (%d, %d): %s" site.x site.y)

(* The first site whose cut passes; else every site's refusal. *)
let cut_first capture sites =
  let rec go refusals = function
    | [] -> Error (String.concat "; " (List.rev refusals))
    | site :: rest -> (
        match cut_at capture site with
        | Ok c -> Ok c
        | Error e -> go (e :: refusals) rest)
  in
  go [] sites

let no_blinks = { EBF.runs = []; rolls = [] }

let cut capture =
  if fits capture then Cut.cut capture
  else
    match find capture with
    | [] ->
        Result.bind (EBF.check_rolls no_blinks) (fun () -> Error "no blinks")
    | sites -> cut_first capture sites
