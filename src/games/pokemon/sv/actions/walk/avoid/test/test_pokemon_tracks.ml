(* Sv_avoid.Pokemon_tracks, placed by the camera's tilt: one Pokémon stays one
   track, and two stay two. The places are made up, as a reader would give
   them. *)
open OUnit2
open Matchers
module Tracks = Sv_avoid.Pokemon_tracks
module Frame = Sv_motion.Plane_frame

let ms = Units.Time_duration.of_ms
let scale = Tracks.by_tilt
let from along : Frame.t = { at = (along, 0.); heading = 0. }

type walk = { tracks : Tracks.track list; gone : float }

(* A player running straight on who reads these places on the line's plane, and
   then runs for [dt]. *)
let read walk (places, dt) =
  let tracks = Tracks.seen ~scale ~from:(from walk.gone) walk.tracks places in
  let gone = walk.gone +. Units.Time_duration.in_seconds dt in
  { tracks = Tracks.moved ~scale ~from:(from gone) ~dt tracks; gone }

(* A picture every 0.2 s, read three times. *)
let readings = [ ms 1.; ms 1.; ms 198. ]

(* The tracks after pictures of these places, (ahead, side) from the player. *)
let after pictures =
  let picture walk places =
    let on_plane gone = List.map (fun (a, s) -> (gone +. a, s)) places in
    List.fold_left
      (fun walk dt -> read walk (on_plane walk.gone, dt))
      walk readings
  in
  (List.fold_left picture { tracks = []; gone = 0. } pictures).tracks

(* It comes at the walk; as the camera tilts its feet read 0.7 farther off, and
   it keeps that far before the player. *)
let read_farther_off _ =
  assert_that
    (after
       [
         [ (2.8, 0.9) ];
         [ (2.4, 0.85) ];
         [ (2., 0.8) ];
         [ (1.6, 0.7) ];
         [ (1.2, 0.6) ];
         [ (1.9, 0.65) ];
         [ (1.9, 0.6) ];
         [ (1.85, 0.5) ];
       ])
    (size_is 1)

let one_beyond_the_other _ =
  let picture i =
    let ahead = 2.4 -. (0.2 *. float_of_int i) in
    [ (ahead, 0.3); (ahead +. 0.8, 0.4) ]
  in
  assert_that (after (List.init 6 picture)) (size_is 2)

let place (t : Tracks.track) = (t.along, t.across)
let near v = float_equal ~epsilon:0.05 v
let at along across = field place (pair (near along) (near across))
let believed = List.filter (Tracks.confirmed ~scale)

(* Looks of two pictures, 0.3 s apart, at three side by side that come into view
   one after the other: none takes another's track. *)
let three_coming_into_view _ =
  let look walk dt =
    let shown (from, place) = if walk.gone >= from then Some place else None in
    let places =
      List.filter_map shown
        [ (0., (7.95, -0.8)); (5.6, (8.79, 0.26)); (5.2, (8.36, -0.22)) ]
    in
    read walk (places, dt)
  in
  let looks = List.concat (List.init 7 (fun _ -> [ ms 30.; ms 300. ])) in
  let walk = List.fold_left look { tracks = []; gone = 4.98 } looks in
  assert_that (believed walk.tracks)
    (unordered_elements_are [ at 7.95 (-0.8); at 8.36 (-0.22); at 8.79 0.26 ])

let one_reading_is_not_believed _ =
  assert_that
    (believed (Tracks.seen ~scale ~from:(from 0.) [] [ (2., 0.) ]))
    is_empty

let a_sure_one_is_believed_at_once _ =
  assert_that
    (believed (Tracks.seen ~scale ~from:(from 0.) ~sure:[ (2., 0.) ] [] []))
    (elements_are [ at 2. 0. ])

(* Unseen for 1.2 s where the camera should show it, a picture every 0.2 s. *)
let hidden ~glimpses =
  let step tracks _ =
    Tracks.moved ~scale ~from:(from 0.) ~dt:(ms 200.) tracks |> fun tracks ->
    Tracks.glimpsed ~scale tracks glimpses
  in
  let stands = Tracks.standing ~along:2. ~across:0. ~hits:Tracks.confirm_hits in
  List.fold_left step [ stands ] (List.init 6 Fun.id)

let a_hidden_one_is_forgotten _ = assert_that (hidden ~glimpses:[]) is_empty

let a_glimpsed_one_is_kept _ =
  assert_that (hidden ~glimpses:[ (2.1, 0.) ]) (elements_are [ at 2. 0. ])

(* Seen again after 1.2 s of glimpses: all of that time counts as watched. *)
let glimpses_do_not_hide_time _ =
  let later = Tracks.moved ~scale ~from:(from 0.) ~dt:(ms 200.) in
  let again =
    later (Tracks.seen ~scale ~from:(from 0.) [] [ (2., 0.) ])
    |> List.map (fun (t : Tracks.track) ->
           { t with hits = 3; seen_for = ms 200. })
  in
  let step tracks _ = Tracks.glimpsed ~scale (later tracks) [ (2., 0.) ] in
  let tracks = List.fold_left step again (List.init 5 Fun.id) in
  let watched (t : Tracks.track) = Units.Time_duration.in_ms t.seen_for in
  assert_that
    (Tracks.seen ~scale ~from:(from 0.) tracks [ (2., 0.) ])
    (elements_are [ field watched (float_equal 1400.) ])

(* The first of these is nearer the second track, which the other sighting is
   nearer still. *)
let nearest_pair_first _ =
  let stands across = Tracks.standing ~along:2. ~across ~hits:3 in
  assert_that
    (Tracks.seen ~scale ~from:(from 0.)
       [ stands 0.; stands 0.6 ]
       [ (2., 0.35); (2., 0.7) ])
    (size_is 2)

(* A lone sighting is gone before 0.5 s. *)
let a_stray_is_forgotten_soon _ =
  let from = from 0. in
  let stray = Tracks.seen ~scale ~from [] [ (2., 0.) ] in
  assert_that (Tracks.moved ~scale ~from ~dt:(ms 500.) stray) is_empty

(* Companions placed at the start stay friendly and absorb their own later
   sightings, while a sure wild Pokémon sighting nearby is not absorbed. *)
let companions_absorb_later_sightings _ =
  let f0 = from 0. in
  let tracks = Tracks.seen ~scale ~from:f0 ~companions:[ (2., 0.5) ] [] [] in
  let tracks = Tracks.moved ~scale ~from:(from 0.2) ~dt:(ms 200.) tracks in
  let tracks = Tracks.seen ~scale ~from:(from 0.2) tracks [ (2.05, 0.5) ] in
  assert_that tracks
    (elements_are
       [ field (fun (t : Tracks.track) -> t.friendly) (equal_to true) ]);
  let with_wild =
    Tracks.seen ~scale ~from:(from 0.2) ~sure:[ (2.05, 0.5) ] tracks []
  in
  assert_that (List.length with_wild) (equal_to 2);
  assert_that
    (List.exists
       (fun (t : Tracks.track) -> (not t.friendly) && t.sure)
       with_wild)
    (equal_to true)

let () =
  run_test_tt_main
    ("Sv_avoid.Pokemon_tracks"
    >::: [
           "read farther off, still one" >:: read_farther_off;
           "one a little beyond the other" >:: one_beyond_the_other;
           "three coming into view" >:: three_coming_into_view;
           "one reading is not believed" >:: one_reading_is_not_believed;
           "a sure one is believed at once" >:: a_sure_one_is_believed_at_once;
           "a hidden one is forgotten" >:: a_hidden_one_is_forgotten;
           "a glimpsed one is kept" >:: a_glimpsed_one_is_kept;
           "glimpses do not hide time" >:: glimpses_do_not_hide_time;
           "the nearest pair first" >:: nearest_pair_first;
           "a stray is forgotten soon" >:: a_stray_is_forgotten_soon;
           "companions absorb later sightings"
           >:: companions_absorb_later_sightings;
         ])
