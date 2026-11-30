module EBF = Eye_blink_frames
module ECM = Eye_change_maps
module Cut = Eye_template_cut

type site = {
  x : int;
  y : int;
  w : int;
  h : int;
  blinks : Eye_blink_frames.found;
}

(* The capture the hand-measured eye boxes were grown to at 1080p (0.046 x
   0.080 of the frame): both eyes, a few pixels of sway and the brow. *)
let width = 89
let height = 87

type settings = {
  spot_side : int;  (** the iris at 1080p, as {!Eye_blink_frames.find}'s *)
  spots_per_frame : int;
  spot_apart : int;  (** pixels between two spots of one frame *)
  band_frames : int;  (** frames sampled for the dialog's band *)
  band_range : int;  (** gray levels a band row spans across and over time *)
  join : int;
      (** a spot joins a group whose first spot is this close on each axis: less
          than the eyes' 33 pixels apart and the 22 between an eye and the cap's
          brim the player's breathing moves (Genome room) *)
  max_sites : int;
}

let settings =
  {
    spot_side = 12;
    spots_per_frame = 3;
    spot_apart = 24;
    band_frames = 30;
    band_range = 16;
    join = 16;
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
  let near a b = Float.abs (a -. b) <= float_of_int settings.join in
  near x g.cx && near y g.cy

let rec place member = function
  | [] ->
      let cx, cy = centre (snd member) in
      [ { cx; cy; members = [ member ] } ]
  | g :: rest when joins g (snd member) ->
      { g with members = member :: g.members } :: rest
  | g :: rest -> g :: place member rest

(* At most [n] of the frames, evenly spread. *)
let sampled capture n =
  let len = ECM.length capture in
  List.init (min n len) (fun k ->
      (ECM.frame capture (k * len / min n len)).image)

(* Row [y]'s span of gray levels across the frames, and across each. *)
let max_gray = 255

let row_range (images : Gray_image.t list) y =
  let lo = ref max_gray and hi = ref 0 in
  List.iter
    (fun (image : Gray_image.t) ->
      for x = 0 to image.width - 1 do
        let v = Gray_image.get image x y in
        lo := min !lo v;
        hi := max !hi v
      done)
    images;
  !hi - !lo

(* The first row of the still band at the bottom of the capture (the dialog
   box the Bike's refusal opens, which freezes the player but not his
   breathing): rows flat across and still over the capture, from the bottom up;
   the capture's height when there is none, or when it would take more than
   half the capture (a fade). *)
let band_top capture =
  let images = sampled capture settings.band_frames in
  let h = (ECM.frame capture 0).image.height in
  let rec up y =
    if y > 0 && row_range images (y - 1) <= settings.band_range then up (y - 1)
    else y
  in
  let top = up h in
  if top < h / 2 then h else top

(* Every frame's spots above the band, largest first: the player's face slides
   under the dialog's edge as he breathes, a change the eye's blinks are not. *)
let all_spots ~top spots =
  Array.to_list spots
  |> List.map
       (List.filter (fun (s : EBF.spot) -> s.y + settings.spot_side <= top))
  |> List.mapi (fun i l -> List.map (fun s -> (i, s)) l)
  |> List.concat
  |> List.stable_sort (fun (_, (a : EBF.spot)) (_, (b : EBF.spot)) ->
         Float.compare b.change a.change)

(* The group's change in each frame: its largest spot there, else none. *)
let group_changes n g =
  let changes = Array.make n 0. in
  List.iter
    (fun (i, (s : EBF.spot)) -> changes.(i) <- Float.max changes.(i) s.change)
    g.members;
  changes

(* The group's closed frames: its change well above its own typical change,
   so a place that moves now and then (the cap's brim as the player breathes)
   sets no bar for the eye, nor the eye for it. *)
let closed_members n g =
  let changes = group_changes n g in
  let limit = EBF.closed_threshold changes in
  let closed = Array.map (fun c -> c > limit) changes in
  (closed, List.filter (fun (i, _) -> closed.(i)) g.members)

let total members =
  List.fold_left (fun t (_, (s : EBF.spot)) -> t +. s.change) 0. members

(* The members' centre, each spot weighted by its change. *)
let weighted_centre members =
  let sx, sy =
    List.fold_left
      (fun (sx, sy) (_, (s : EBF.spot)) ->
        let x, y = centre s in
        (sx +. (s.change *. x), sy +. (s.change *. y)))
      (0., 0.) members
  in
  (sx /. total members, sy /. total members)

(* The [n]-pixel window centred on [c], inside [size]. *)
let around c n size =
  let start = int_of_float (Float.round (c -. (float_of_int n /. 2.))) in
  max 0 (min (size - n) start)

type ranked = { site : site; on_tick : bool; change : float }

(* The site's window, centred on [(cx, cy)] inside the capture. *)
let window (image : Gray_image.t) (cx, cy) blinks =
  let w = min width image.width and h = min height image.height in
  { x = around cx w image.width; y = around cy h image.height; w; h; blinks }

let site_of capture g =
  let image = (ECM.frame capture 0).image in
  let closed, members = closed_members (ECM.length capture) g in
  if members = [] then None
  else
    let blinks = EBF.blinks capture closed in
    Some
      {
        site = window image (weighted_centre members) blinks;
        on_tick = Result.is_ok (EBF.check_rolls blinks);
        change = total members;
      }

let rolls r = List.length r.site.blinks.rolls

(* Blinks on the tick first, then the most rolls, then the most change. *)
let better a b =
  match (a.on_tick, b.on_tick) with
  | true, false -> -1
  | false, true -> 1
  | _ -> (
      match Int.compare (rolls b) (rolls a) with
      | 0 -> Float.compare b.change a.change
      | c -> c)

let ranked capture =
  if ECM.length capture = 0 then []
  else
    EBF.spots ~side:settings.spot_side ~count:settings.spots_per_frame
      ~apart:settings.spot_apart capture
    |> all_spots ~top:(band_top capture)
    |> List.fold_left (fun groups m -> place m groups) []
    |> List.filter_map (site_of capture)
    |> List.stable_sort better
    |> List.filteri (fun k _ -> k < settings.max_sites)

let find capture = List.map (fun r -> r.site) (ranked capture)

(* A site off the tick holds at most one roll worth cutting on: watch on. *)
let rolls_seen capture =
  if fits capture then List.length (EBF.find capture).rolls
  else
    match ranked capture with
    | r :: _ when r.on_tick -> rolls r
    | r :: _ -> min 1 (rolls r)
    | [] -> 0

let crop capture site =
  List.init (ECM.length capture) (ECM.frame capture)
  |> List.filter_map (fun (f : ECM.frame) ->
         Gray_image.crop f.image ~x:site.x ~y:site.y ~w:site.w ~h:site.h
         |> Option.map (fun image -> { f with image }))
  |> Array.of_list |> ECM.of_frames

(* A window the cut is tried in, above the band: a site, its blinks found in
   the whole capture, or one of the column's, its blinks found in it. *)
type window = { box : site; blinks : EBF.found option }

let above_band ~top (box : site) = { box with h = min box.h (top - box.y) }

let cut_at capture { box; blinks } =
  let frames = crop capture box in
  (match blinks with
  | Some found -> Cut.cut_blinks frames found
  | None -> Cut.cut frames)
  |> Result.map (fun (c : Cut.cut) ->
         { c with x = c.x + box.x; y = c.y + box.y })
  |> Result.map_error (Printf.sprintf "at (%d, %d): %s" box.x box.y)

(* The first window whose cut passes; else every window's refusal. *)
let cut_first capture windows =
  let rec go refusals = function
    | [] -> Error (String.concat "; " (List.rev refusals))
    | w :: rest -> (
        match cut_at capture w with
        | Ok c -> Ok c
        | Error e -> go (e :: refusals) rest)
  in
  go [] windows

let no_blinks = { EBF.runs = []; rolls = [] }

(* Windows down the middle of the capture, half a site apart, from the band
   up: where the player's face is in every room (his eyes at x 70-120 of the
   capture in the Soul and Genome rooms), for when the whole capture's change
   finds no eye (the Genome room's chamber: Mewtwo and the swaying light
   change every pixel, so a blink stands out only in a window lined up on the
   player). *)
let column capture ~top =
  let image = (ECM.frame capture 0).image in
  let w = min width image.width and h = min height top in
  let x = (image.width - w) / 2 in
  let rec from y acc =
    let acc =
      { box = { x; y; w; h; blinks = no_blinks }; blinks = None } :: acc
    in
    if y <= 0 then List.rev acc else from (max 0 (y - (h / 2))) acc
  in
  if h <= 0 then [] else from (top - h) []

let cut capture =
  if fits capture then Cut.cut capture
  else
    let top = band_top capture in
    let sites =
      List.map
        (fun (s : site) -> { box = above_band ~top s; blinks = Some s.blinks })
        (find capture)
    in
    match sites @ column capture ~top with
    | [] ->
        Result.bind (EBF.check_rolls no_blinks) (fun () -> Error "no blinks")
    | windows -> cut_first capture windows
