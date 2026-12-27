(* Pokémon made up for the tests of the ways past them, on the walk's plane:
   (along its line, across it). *)
module Tracks = Sv_avoid.Pokemon_tracks

let standing (along, across) =
  Tracks.standing ~along ~across ~hits:Tracks.confirm_hits

(* One known to walk at this speed. *)
let walking ~speed:(va, vc) place : Tracks.track =
  let t = standing place in
  { t with a = { t.a with vel = va }; c = { t.c with vel = vc } }
