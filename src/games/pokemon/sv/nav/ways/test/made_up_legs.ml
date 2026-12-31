(* Legs and pictures made up for the tests of a walk led by its legs. *)
open Sv_rules.Route_legs
module Shown = Sv_ways.Way_shown

let leg ?(name = "leg") ?(go = Ahead) ?toward ?left ?right until =
  {
    name;
    note = None;
    go;
    toward;
    keep = None;
    slope = None;
    beside = { left; right };
    until;
  }

(* Taken at 0 ms, with the camera at 0 degrees, and nothing in it. *)
let nothing : Shown.t =
  {
    at_ms = 0.;
    camera = 0.;
    ground = None;
    sights = [];
    walls = { on_left = None; on_right = None };
    riverbed = None;
    grass_beyond = None;
    near = None;
    gained = None;
  }

let sight landmark left right : Shown.sight = { landmark; left; right }
let shows sights = { nothing with sights }

(* Ground ahead seen at -300. was seen 300 ms before the picture. *)
let shown_at at_ms (picture : Shown.t) =
  let seen (near : Shown.near) = { near with at_ms = at_ms +. near.at_ms } in
  { picture with at_ms; near = Option.map seen picture.near }

(* The state after so many pictures of each kind, in order, [step_ms] apart. *)
let watch look ~step_ms start pictures =
  List.concat_map (fun (n, picture) -> List.init n (fun _ -> picture)) pictures
  |> List.mapi (fun i -> shown_at (float_of_int i *. step_ms))
  |> List.fold_left look start
