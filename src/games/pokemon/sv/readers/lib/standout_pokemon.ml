open Standout_shapes
open Standout_looks

type kind = Warm | Dark_blue | Red_and_white | Violet | Vivid
type sighting = { kind : kind; at : Overworld_pokemon.sighting }

let probe_id = "sv.standout_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* Shaded grass is hue 75-90, sunlit about 61, and blue soil in the shade up to
   100, so everything from 34 to 100 is ground. *)
let ground = Switch.Find_probe.filter { min = 0xff223719; max = 0xff64ffff }
let min_area = 60.
let ring_px = 12.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ ground ], ring_px)
       ~filters:Standout_colours.filters ~min_area ())

type stance = {
  min_best_ring : float;
  min_ringed : float;
  aspects : range;
  heights : range;
  min_width : float;
  min_solid : float;
}

(* Something that stands on the grass, not a strip of rock, soil or light. *)
let stance =
  {
    min_best_ring = 0.5;
    min_ringed = 0.6;
    aspects = { low = 0.25; high = 2.6 };
    heights = { low = 24.; high = 600. };
    min_width = 14.;
    min_solid = 0.2;
  }

(* The player has no orange or yellow but the hair's: a Pokémon that much of it
   beside the player is hidden by the player's own middle alone. *)
let in_open s =
  if s.colours.warm >= orange_body then
    Standout_place.beside_players_middle s.box
  else Standout_place.possible_but_low s.box

let stands stance s =
  in_open s
  && s.best_ring >= stance.min_best_ring
  && s.ringed >= stance.min_ringed
  && within stance.aspects (aspect s)
  && within stance.heights (height s.box)
  && width s.box >= stance.min_width
  && s.solid > stance.min_solid

let stands_out = stands stance

(* Far off a Pawmi is an orange dot with grass all round. *)
let far_stance =
  {
    stance with
    min_best_ring = 0.9;
    min_ringed = 0.85;
    heights = { low = 12.; high = 24. };
    min_width = 9.;
  }

let far_look = { low_warm_look with warm_share = { any with low = 0.9 } }
let far_feet = { low = 560.; high = 750. }
let low_looks = [ (Warm, low_warm_look) ]

let looks =
  [
    (Warm, warm_look);
    (Red_and_white, red_and_white_look);
    (Dark_blue, dark_blue_look);
    (Violet, small_violet_look);
    (Violet, large_violet_look);
  ]

(* A piece of a yellow door frame between its ivy can have as little of the
   paint's hue as a Pokémon's tail. The yellow beside it tells them apart: by a
   piece of wall it is more wall (0.87 of it paint or more), by a tail it is the
   body (0.36 at most). *)
let least_paint_of_wall = 0.3
let least_paint_beside = 2000.
let least_paint_of_beside = 0.6

let part_of_a_wall s =
  paint_of_warm s >= least_paint_of_wall
  && s.paint_beside >= least_paint_beside
  && s.paint_beside >= least_paint_of_beside *. s.warm_beside

(* A Raichu's tail is such a dot too, over a body six times as large; the others
   of a pack are up to three times as large as one. *)
let body_beside = 4.

let part_of_a_body s =
  s.most_warm_beside >= body_beside *. s.solid *. width s.box *. height s.box

let far_off s =
  within far_feet s.box.bottom
  && stands far_stance s && fits s far_look
  && not (part_of_a_body s)

let kind_of s =
  let looks =
    if Standout_place.part_of_a_person s.box then low_looks else looks
  in
  if part_of_a_wall s || s.beam then None
  else if stands_out s then
    List.find_opt (fun (_, look) -> fits s look) looks |> Option.map fst
  else if far_off s then Some Warm
  else None

let where s : Overworld_pokemon.sighting =
  let b = s.box in
  { x = b.left; y = b.top; w = width b; h = height b; grass = s.best_ring }

let sighting_of s = Option.map (fun kind -> { kind; at = where s }) (kind_of s)
let nearer a b = compare (b.at.y +. b.at.h) (a.at.y +. a.at.h)

(* A body read by its colour alone whose whole shape was read too, or that was
   read by another of its colours, is that Pokémon once. *)
let with_bodies kind bodies sightings =
  let add found box =
    if List.exists (fun s -> touch box (Violet_body.box_at s.at)) found then
      found
    else { kind; at = Violet_body.sighting box } :: found
  in
  List.fold_left add sightings bodies

(* Beside the player's arm a body is one shape with the sleeve: its orange alone
   is read as well. Only a pack's Pawmi are so solid there and not of the walls'
   paint. *)
let solid_body = 0.45

let orange_bodies found =
  let alone s =
    Standout_place.beside_player s.box
    && stands { stance with min_solid = solid_body } s
    && fits s low_warm_look
  in
  List.filter Standout_colours.(among [ Warm; Wall_paint ]) found
  |> shapes |> List.filter alone
  |> List.map (fun s -> s.box)

let blobs m = Switch.Find_probe.read m probe_id

let seen m =
  let found = blobs m in
  shapes found
  |> List.filter_map sighting_of
  |> with_bodies Warm (orange_bodies found)
  |> with_bodies Violet (Violet_body.seen found)
  |> with_bodies Vivid (Vivid_body.seen found)
  |> List.sort nearer

let sightings m = List.map (fun s -> s.at) (seen m)

(* What may be a near Pokémon, though letters, the picture's edge or a companion
   hide half of it: its feet this low, its sides this long, and this share of
   what is round it grass. *)
type near = { feet : float; side : float; ring : float }

let near = { feet = 650.; side = 24.; ring = 0.3 }

let may_be_near s =
  s.box.bottom >= near.feet && in_open s
  && height s.box >= near.side
  && width s.box >= near.side
  && s.best_ring >= near.ring

let doubtful m =
  shapes ~near:true (blobs m) |> List.filter may_be_near |> List.map where
