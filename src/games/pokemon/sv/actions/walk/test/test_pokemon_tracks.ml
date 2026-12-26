(* Sv_walk.Pokemon_tracks, placed by the camera's tilt: one Pokémon stays one
   track, and two stay two. The places are made up, as a reader would give
   them. *)
open OUnit2
open Matchers
module Tracks = Sv_walk.Pokemon_tracks

let scale = Tracks.by_tilt

type walk = { tracks : Tracks.track list; gone : float }

(* A player running straight on who reads these places on the line's plane, and
   then runs for [ms]. *)
let read walk (places, ms) =
  let from = (walk.gone, 0.) in
  let tracks = Tracks.seen ~scale ~from walk.tracks places in
  let gone = walk.gone +. (ms /. Tracks.ms_per_s) in
  { tracks = Tracks.moved ~scale ~walk:(gone, 0.) ~dt_ms:ms tracks; gone }

(* A picture every 0.2 s, read three times. *)
let readings = [ 1.; 1.; 198. ]

(* The tracks after pictures of these places, (ahead, side) from the player. *)
let after pictures =
  let picture walk places =
    let on_plane gone = List.map (fun (a, s) -> (gone +. a, s)) places in
    List.fold_left
      (fun walk ms -> read walk (on_plane walk.gone, ms))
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
  let look walk ms =
    let shown (from, place) = if walk.gone >= from then Some place else None in
    let places =
      List.filter_map shown
        [ (0., (7.95, -0.8)); (5.6, (8.79, 0.26)); (5.2, (8.36, -0.22)) ]
    in
    read walk (places, ms)
  in
  let looks = List.concat (List.init 7 (fun _ -> [ 30.; 300. ])) in
  let walk = List.fold_left look { tracks = []; gone = 4.98 } looks in
  assert_that (believed walk.tracks)
    (unordered_elements_are [ at 7.95 (-0.8); at 8.36 (-0.22); at 8.79 0.26 ])

let one_reading_is_not_believed _ =
  assert_that (believed (Tracks.seen ~scale [] [ (2., 0.) ])) is_empty

let a_sure_one_is_believed_at_once _ =
  assert_that
    (believed (Tracks.seen ~scale ~sure:[ (2., 0.) ] [] []))
    (elements_are [ at 2. 0. ])

(* Unseen for 1.2 s where the camera should show it, a picture every 0.2 s. *)
let hidden ~glimpses =
  let step tracks _ =
    Tracks.moved ~scale ~walk:(0., 0.) ~dt_ms:200. tracks |> fun tracks ->
    Tracks.glimpsed ~scale tracks glimpses
  in
  let stands = Tracks.standing ~along:2. ~across:0. ~hits:Tracks.confirm_hits in
  List.fold_left step [ stands ] (List.init 6 Fun.id)

let a_hidden_one_is_forgotten _ = assert_that (hidden ~glimpses:[]) is_empty

let a_glimpsed_one_is_kept _ =
  assert_that (hidden ~glimpses:[ (2.1, 0.) ]) (elements_are [ at 2. 0. ])

let () =
  run_test_tt_main
    ("Sv_walk.Pokemon_tracks"
    >::: [
           "read farther off, still one" >:: read_farther_off;
           "one a little beyond the other" >:: one_beyond_the_other;
           "three coming into view" >:: three_coming_into_view;
           "one reading is not believed" >:: one_reading_is_not_believed;
           "a sure one is believed at once" >:: a_sure_one_is_believed_at_once;
           "a hidden one is forgotten" >:: a_hidden_one_is_forgotten;
           "a glimpsed one is kept" >:: a_glimpsed_one_is_kept;
         ])
