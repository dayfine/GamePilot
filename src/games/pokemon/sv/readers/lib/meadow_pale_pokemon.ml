let probe_id = "sv.meadow_pale_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* Ranges as OpenCV's 8-bit HSV, written 0xffHHSSVV as {!Overworld_pokemon}'s:
   violet to lilac is hue 112 to 135, pale or not; pink 136 to 164 and red-pink
   165 to 179, both of low saturation; all of value 150 or more. *)
let violet = Switch.Find_probe.filter { min = 0xff700896; max = 0xff87ffff }
let pink = Switch.Find_probe.filter { min = 0xff880c96; max = 0xffa46eff }
let red_pink = Switch.Find_probe.filter { min = 0xffa50c96; max = 0xffb36eff }
let grass = Switch.Find_probe.filter { min = 0xff22371e; max = 0xff5cffff }

type sizes = {
  min_area : float;
  max_area : float;
  ring_px : float;
  stray_px : float;
}

let sizes =
  { min_area = 100.; max_area = 60000.; ring_px = 12.; stray_px = 24. }

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~max_area:sizes.max_area
       ~margin:sizes.stray_px ~ground:([ grass ], sizes.ring_px)
       ~filters:[ violet; pink; red_pink ] ~min_area:sizes.min_area ())

(* A blob is a Pokémon when it passes one clause of its colour: at least this
   many pixels, this share of grass in the ring around it, at most this many
   stray pixels of its colour near it (over its own), and less tall than this
   over its width. A large violet blob needs little grass (a Venomoth against
   the sky), a small one much; pink beside a rock reads a low ring. *)
type clause = { area : float; ring : float; stray : float; tall : float }

let clauses filter =
  match filter with
  | 0 ->
      [
        { area = 300.; ring = 0.15; stray = 0.6; tall = 4. };
        { area = 100.; ring = 0.5; stray = 0.6; tall = 4. };
      ]
  | 1 ->
      [
        { area = 300.; ring = 0.2; stray = 0.3; tall = 2. };
        { area = 100.; ring = 0.45; stray = 0.6; tall = 2. };
      ]
  | _ -> [ { area = 100.; ring = 0.45; stray = 0.6; tall = 2. } ]

(* Wider or taller than this is a cliff face or the sky, and much wider than
   tall a subtitle's bar. *)
type shape = { max_w : float; max_h : float; max_aspect : float }

let shape = { max_w = 400.; max_h = 320.; max_aspect = 5. }

(* A crystal tree glitters in these colours: a blob with more than this many
   other blobs of the probe centred within this many pixels of its box is its
   glitter. *)
type clutter = { radius : float; neighbours : int }

let clutter = { radius = 250.; neighbours = 5 }

(* Boxes this near are one Pokémon: a Venomoth's wings, a Chansey's ears. *)
let join_px = 8.
let half = 0.5

let passes (b : Wire.Blob_find.blob) c =
  b.fill *. b.w *. b.h >= c.area
  && Option.value ~default:0. b.ground >= c.ring
  && Option.value ~default:0. b.stray <= c.stray
  && b.h /. b.w < c.tall

(* The player stands at screen centre with a red pack, this reader's own
   red-pink: at the walking camera the player's box is about 900 to 1044
   across and 600 to 924 down. The red gloves swing out to either side when
   turning; they are 14 pixels tall. (The herd reader looks for a yellow the
   player does not wear, and has no such box: it hid a Girafarig dead ahead.) *)
type player = {
  left : float;
  right : float;
  top : float;
  bottom : float;
  hands_left : float;
  hands_right : float;
  hand_height : float;
}

let player =
  {
    left = 840.;
    right = 1100.;
    top = 540.;
    bottom = 900.;
    hands_left = 760.;
    hands_right = 1200.;
    hand_height = 24.;
  }

let overlaps ~left ~right (b : Wire.Blob_find.blob) =
  b.x +. b.w > left
  && b.x < right
  && b.y +. b.h > player.top
  && b.y < player.bottom

let overlaps_player (b : Wire.Blob_find.blob) =
  overlaps ~left:player.left ~right:player.right b
  || b.h < player.hand_height
     && overlaps ~left:player.hands_left ~right:player.hands_right b

let shaped (b : Wire.Blob_find.blob) =
  b.h > 0. && b.w > 0.
  && b.w /. b.h < shape.max_aspect
  && b.w <= shape.max_w && b.h <= shape.max_h

let near (b : Wire.Blob_find.blob) (o : Wire.Blob_find.blob) =
  let dx = Float.abs (o.x +. (o.w *. half) -. (b.x +. (b.w *. half))) in
  let dy = Float.abs (o.y +. (o.h *. half) -. (b.y +. (b.h *. half))) in
  dx <= clutter.radius +. (b.w *. half) && dy <= clutter.radius +. (b.h *. half)

let glitter blobs b =
  List.length (List.filter (fun o -> o != b && near b o) blobs)
  > clutter.neighbours

let touch (a : Overworld_pokemon.sighting) (b : Overworld_pokemon.sighting) =
  a.x <= b.x +. b.w +. join_px
  && b.x <= a.x +. a.w +. join_px
  && a.y <= b.y +. b.h +. join_px
  && b.y <= a.y +. a.h +. join_px

let union (a : Overworld_pokemon.sighting) (b : Overworld_pokemon.sighting) :
    Overworld_pokemon.sighting =
  let x = Float.min a.x b.x and y = Float.min a.y b.y in
  {
    x;
    y;
    w = Float.max (a.x +. a.w) (b.x +. b.w) -. x;
    h = Float.max (a.y +. a.h) (b.y +. b.h) -. y;
    grass = Float.max a.grass b.grass;
  }

(* Boxes that touch joined, until none do. *)
let rec joined boxes =
  let add (out, changed) b =
    match List.partition (touch b) out with
    | [], _ -> (b :: out, changed)
    | hit, rest -> (List.fold_left union b hit :: rest, true)
  in
  let out, changed = List.fold_left add ([], false) boxes in
  if changed then joined out else out

let sightings m =
  let blobs = Switch.Find_probe.read m probe_id in
  List.filter
    (fun (b : Wire.Blob_find.blob) ->
      shaped b
      && List.exists (passes b) (clauses b.filter)
      && Overworld_pokemon.on_ground b
      && (not (overlaps_player b))
      && not (glitter blobs b))
    blobs
  |> List.map Overworld_pokemon.sighting_of
  |> joined
  |> List.sort (fun (a : Overworld_pokemon.sighting) b ->
         compare (b.y +. b.h) (a.y +. a.h))
