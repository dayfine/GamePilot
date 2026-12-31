(* Sv_walk_live.Way_ahead on made-up pictures: grass or nothing round the feet,
   strips of rock or of a riverbed beyond the grass, and made-up landmarks whose
   reader is sure once enough pictures with its own probe have come. *)

open OUnit2
open Matchers
module Ahead = Sv_walk_live.Way_ahead
module Sight = Sv_walk_live.Landmark_sight
module Shown = Sv_ways.Way_shown
module Legs = Sv_rules.Route_legs
module Estimate = Sv_place.Walk_estimate
open Sv_readers

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

module Made_up (Kind : sig
  val name : string
  val needs : int
end) : Sv_walk_live.Landmark_reader.S = struct
  type t = { races : int; shown : int; seen : Sight.t option }

  let read_by = Kind.name
  let none = { races = 0; shown = 0; seen = None }
  let begins t = { t with races = t.races + 1 }

  let probes t ~picture =
    let any = List.hd (Overworld.probes ~picture) in
    if t.races > 0 then [ { any with id = Kind.name } ] else []

  (* From the camera's direction to 10 degrees right of it. *)
  let look t ~camera (m : Effects.measurements) =
    if List.mem_assoc Kind.name m.probes then
      let seen : Sight.t =
        { left = camera; right = camera +. 10.; at_ms = m.t_ms }
      in
      let shown = t.shown + 1 in
      { t with shown; seen = (if shown < Kind.needs then None else Some seen) }
    else t

  let last t = t.seen
end

module Trees = Made_up (struct
  let name = "tree_reader"
  let needs = 1
end)

module Huts = Made_up (struct
  let name = "huts_reader"
  let needs = 1
end)

module Rocks = Made_up (struct
  let name = "rock_reader"
  let needs = 2
end)

let nothing : Legs.beside = { left = None; right = None }

let leg ?toward ?(beside = nothing) name until : Legs.leg =
  {
    name;
    note = None;
    go = Ahead;
    toward;
    keep = None;
    slope = None;
    beside;
    until;
  }

let dialog = Legs.Scene Dialog
let plain = leg "plain" dialog
let by_the_wall = leg "wall" dialog ~beside:{ nothing with right = Some Wall }
let river_on_the_left = { nothing with left = Some River }
let river_on_the_right = { nothing with right = Some River }
let onto_bare = Legs.On_ground { ground = Bare; after = None }
let down_to_the_river = leg "down" onto_bare ~beside:river_on_the_left
let down_on_the_right = leg "down right" onto_bare ~beside:river_on_the_right
let across_the_river = leg "across" (On_ground { ground = Grass; after = None })
let along_the_river = leg "along" dialog ~beside:river_on_the_left

let by_a_drop =
  leg "drop" dialog ~beside:{ left = Some Drop; right = Some Fence }

let past_the_tree =
  leg "tree" (In_sight "huts") ~toward:(Pass { landmark = "tree"; on = Right })

let to_the_huts = leg "huts" dialog ~toward:(To "huts")
let landmark name read_by : Legs.landmark = { name; looks = name; read_by }
let to_the_rock = leg "rock" dialog ~toward:(To "rock")

let all_three =
  [
    landmark "tree" "tree_reader";
    landmark "huts" "huts_reader";
    landmark "rock" "rock_reader";
  ]

let route ?(landmarks = all_three) legs =
  match Legs.make ~legs ~landmarks with
  | Ok route -> route
  | Error why -> assert_failure why

(* The camera looks this way all along. *)
let looking heading =
  ref
    (Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
       ~tilt:15.
       { x = 0.; y = 0.; heading })

let made ?(camera = 30.) route =
  Ahead.make ~picture
    ~readers:[ (module Trees); (module Huts); (module Rocks) ]
    route (looking camera)

let ahead ?camera route =
  match made ?camera route with Ok t -> t | Error why -> assert_failure why

(* A race begins on the leg last asked for. *)
let race t =
  let heard = Ahead.listener t in
  heard.begins
    { estimate = looking 30.; course = (fun ~t_ms:_ -> None); downhill = false };
  heard

let the_walk =
  route
    [
      plain;
      by_the_wall;
      down_to_the_river;
      down_on_the_right;
      across_the_river;
      along_the_river;
      by_a_drop;
      past_the_tree;
      to_the_huts;
      to_the_rock;
    ]

let blob filter x y w h : Wire.Blob_find.blob =
  {
    filter;
    x;
    y;
    w;
    h;
    fill = 1.;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

type feet = All_grass | Half | No_grass

let overworld =
  let ball (p : Wire.probe_spec) =
    (p.id, Wire.Color_count { fraction = 0.2; mean = None })
  in
  List.map ball (Overworld.probes ~picture)

let round_the_feet feet =
  let share =
    match feet with All_grass -> 1. | Half -> 0.3 | No_grass -> 0.
  in
  let fill (p : Wire.probe_spec) =
    let w = p.box.w *. 1920. *. share and h = p.box.h *. 1080. in
    (p.id, Wire.Find { blobs = [ blob 0 0. 0. w h ] })
  in
  List.map fill (Floor_underfoot.probes ~picture)

(* Beyond the grass: rock from the picture's middle on, riverbed left of it. *)
let beyond =
  let strip i (p : Wire.probe_spec) =
    let kind = if i >= 20 then 1 else 3 in
    let blobs = [ blob 0 0. 300. 48. 460.; blob kind 0. 0. 48. 300. ] in
    (p.id, Wire.Find { blobs })
  in
  List.mapi strip (Beyond_grass.probes ~picture)

let shows kind = (kind, Wire.Color_count { fraction = 1.; mean = None })
let shot t_ms probes : Effects.measurements = { seq = 1; t_ms; probes }

(* What is known after a race of these pictures on this leg. *)
let after ?(leg = plain) ?camera pictures =
  let t = ahead ?camera the_walk in
  ignore (Ahead.newest t ~leg);
  let heard = race t in
  List.iter heard.saw pictures;
  heard.ended ();
  Ahead.newest t ~leg

let near = float_equal ~epsilon:0.1

let test_a_picture _ =
  assert_that (after []) is_none;
  let m = shot 5_000. (overworld @ round_the_feet All_grass @ beyond) in
  assert_that
    (after [ shot 4_000. overworld; m ])
    (is_some_and (fun (seen : Shown.t) ->
         assert_that seen.at_ms (float_equal ~epsilon:0. 5_000.);
         assert_that seen.camera (near 30.);
         assert_that seen.sights is_empty;
         assert_that seen.walls.on_left is_none;
         assert_that seen.walls.on_right (is_some_and (near 30.));
         (* Its middle strip is 456 pixels left of the picture's middle: 19.9
            degrees. *)
         assert_that seen.riverbed (is_some_and (near 10.1))))

(* Grass over the riverbed in the picture's middle eight strips, and round the
   feet below it. *)
let far_bank =
  let strip i (p : Wire.probe_spec) =
    let near = blob 0 0. 560. 48. 200. in
    let far = if i >= 16 && i < 24 then [ blob 0 0. 200. 48. 60. ] else [] in
    (p.id, Wire.Find { blobs = (near :: far) @ [ blob 3 0. 0. 48. 200. ] })
  in
  List.mapi strip (Beyond_grass.probes ~picture)

let test_grass_past_the_riverbed _ =
  let grass probes =
    Option.bind
      (after ~leg:across_the_river [ shot 5_000. (overworld @ probes) ])
      (fun (seen : Shown.t) -> seen.grass_beyond)
  in
  assert_that (grass far_bank) (is_some_and (near 30.));
  assert_that (grass beyond) is_none

(* Headings are told from -180 to 180. *)
let test_a_heading_wraps _ =
  assert_that
    (after ~camera:(-170.) [ shot 5_000. (overworld @ beyond) ])
    (is_some_and (fun (seen : Shown.t) ->
         assert_that seen.riverbed (is_some_and (near 170.1))))

let test_the_ground _ =
  let ground feet =
    Option.bind
      (after [ shot 5_000. (overworld @ round_the_feet feet) ])
      (fun (seen : Shown.t) -> seen.ground)
  in
  assert_that (ground All_grass) (is_some_and (equal_to Legs.Grass));
  assert_that (ground No_grass) (is_some_and (equal_to Legs.Bare));
  assert_that (ground Half) is_none

let test_a_battle's_screen_is_not_read _ =
  assert_that
    (after [ shot 4_000. overworld; shot 5_000. (round_the_feet All_grass) ])
    (is_some_and (fun (seen : Shown.t) ->
         assert_that seen.at_ms (float_equal ~epsilon:0. 4_000.)))

(* The picture moved, though nothing of the ground can be told from it. *)
let moved t_ms =
  let shift : Wire.Pixel_shifts.shift = { dx = 0.; dy = 0.; miss = 9. } in
  ( "sv.ground_ahead.shifts",
    Wire.Pixel_shifts
      { seq = 0; t_ms; dt_ms = 200.; cols = 1; rows = 1; shifts = [| shift |] }
  )

let test_the_ground_close_ahead _ =
  let run t_ms = shot t_ms (moved t_ms :: overworld) in
  let battle t_ms = shot t_ms [ moved t_ms ] in
  let near_at pictures =
    Option.bind (after pictures) (fun (seen : Shown.t) -> seen.near)
    |> Option.map (fun (near : Shown.near) -> near.at_ms)
  in
  let is_of ms = is_some_and (float_equal ~epsilon:0. ms) in
  assert_that (near_at [ run 4_000. ]) is_none;
  assert_that (near_at [ run 4_000.; run 4_200. ]) (is_of 4_200.);
  assert_that
    (near_at [ run 4_000.; run 4_200.; battle 4_400.; run 4_500. ])
    is_none;
  assert_that
    (near_at [ run 4_000.; battle 4_400.; run 4_500.; run 4_700. ])
    (is_of 4_700.)

let test_landmarks_on_any_leg _ =
  let m =
    shot 5_000. (overworld @ List.map shows [ "tree_reader"; "huts_reader" ])
  in
  let seen leg =
    match after ~leg [ m ] with
    | Some seen -> seen.sights
    | None -> assert_failure "the picture was not read"
  in
  let sight name (s : Shown.sight) =
    assert_that s.landmark (equal_to ~printer:Fun.id name);
    assert_that s.left (near 30.);
    assert_that s.right (near 40.)
  in
  let both = elements_are [ sight "tree"; sight "huts" ] in
  assert_that (seen plain) both;
  assert_that (seen to_the_huts) both

(* A landmark out of view is not where it was seen before. *)
let test_a_sight_is_of_its_picture _ =
  assert_that
    (after ~leg:to_the_huts
       [ shot 4_000. (shows "huts_reader" :: overworld); shot 5_000. overworld ])
    (is_some_and (fun (seen : Shown.t) -> assert_that seen.sights is_empty))

let test_a_reader_remembers _ =
  let shown t_ms = shot t_ms (shows "rock_reader" :: overworld) in
  let rock (s : Shown.sight) =
    assert_that s.landmark (equal_to ~printer:Fun.id "rock")
  in
  let sights pictures matches =
    assert_that
      (after ~leg:to_the_rock pictures)
      (is_some_and (fun (seen : Shown.t) -> assert_that seen.sights matches))
  in
  sights [ shown 4_000. ] is_empty;
  sights [ shown 4_000.; shown 4_100. ] (elements_are [ rock ])

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)
let without these = List.filter (fun id -> not (List.mem id these))

(* What a race on this leg asks beyond what every race does. *)
let asked leg =
  let t = ahead the_walk in
  ignore (Ahead.newest t ~leg);
  let heard = race t in
  let always =
    ids
      (Overworld.probes ~picture
      @ Floor_underfoot.probes ~picture
      @ Sv_walk_live.Ground_ahead.probes
          (Sv_walk_live.Ground_ahead.start ~picture))
    @ [ "tree_reader"; "huts_reader"; "rock_reader" ]
  in
  let all = ids (heard.probes ()) in
  assert_that (without all always) is_empty;
  without always all

let test_what_a_leg_asks _ =
  let are expected =
    elements_are (List.map (equal_to ~printer:Fun.id) expected)
  in
  let strips = are (ids (Beyond_grass.probes ~picture)) in
  assert_that (asked plain) is_empty;
  assert_that (asked by_a_drop) is_empty;
  assert_that (asked by_the_wall) strips;
  assert_that (asked down_to_the_river) strips;
  assert_that (asked down_on_the_right) strips;
  assert_that (asked across_the_river) strips;
  assert_that (asked along_the_river) is_empty;
  assert_that (asked to_the_huts) is_empty

let test_the_first_leg_is_asked_for_at_first _ =
  let t = ahead (route ~landmarks:[] [ by_the_wall; plain ]) in
  let strips = ids (Beyond_grass.probes ~picture) in
  let asked = ids ((Ahead.listener t).probes ()) in
  assert_that (without asked strips) is_empty

let refuses text route =
  assert_that (made route) (is_error_and_holds (contains_substring text))

let test_what_no_reader_finds _ =
  refuses "\"beam_reader\" for the landmark \"beam\""
    (route
       ~landmarks:[ landmark "beam" "beam_reader" ]
       [ leg "to the beam" dialog ~toward:(To "beam") ]);
  refuses "\"along\": no reader finds a wall on the left"
    (route ~landmarks:[]
       [ plain; leg "along" dialog ~beside:{ nothing with left = Some Wall } ])

let () =
  run_test_tt_main
    ("what a walk's pictures show of the way"
    >::: [
           "a picture" >:: test_a_picture;
           "grass past the riverbed" >:: test_grass_past_the_riverbed;
           "a heading wraps" >:: test_a_heading_wraps;
           "the ground" >:: test_the_ground;
           "a battle's screen is not read"
           >:: test_a_battle's_screen_is_not_read;
           "the ground close ahead" >:: test_the_ground_close_ahead;
           "landmarks on any leg" >:: test_landmarks_on_any_leg;
           "a sight is of its picture" >:: test_a_sight_is_of_its_picture;
           "a reader remembers" >:: test_a_reader_remembers;
           "what a leg asks" >:: test_what_a_leg_asks;
           "the first leg is asked for at first"
           >:: test_the_first_leg_is_asked_for_at_first;
           "what no reader finds" >:: test_what_no_reader_finds;
         ])
