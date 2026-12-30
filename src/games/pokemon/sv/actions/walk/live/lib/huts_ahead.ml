open Sv_readers
module Sight = Landmark_sight

type edge = { line : Grass_edge.line; seen_ms : float }

type t = {
  newest : edge option;
  asked : edge option;  (** the one the race's panels are looked for near *)
  once : Sight.t option;  (** the last reading, agreed with or not *)
  last : Sight.t option;
}

let read_by = "station_huts"
let none = { newest = None; asked = None; once = None; last = None }
let begins t = { t with asked = t.newest }

let probes t ~picture =
  let panels edge = Station_huts.probe ~picture edge.line in
  Grass_edge.line_probes ~picture @ Option.fold ~none:[] ~some:panels t.asked

(* The picture has moved on too far from an older edge: panels near it are
   often not the huts'. *)
let oldest_edge_ms = 1_250.

(* Two readings further apart than this are not in a row. *)
let in_a_row_ms = 700.
let agree_deg = 5.

let read_huts t (m : Effects.measurements) =
  match t.asked with
  | Some edge when m.t_ms -. edge.seen_ms <= oldest_edge_ms ->
      let on line = Station_huts.read line m in
      let row = Option.bind (Grass_edge.line m) on in
      if Option.is_some row then row else on edge.line
  | Some _ | None -> None

let agree (a : Sight.t) (b : Sight.t) =
  let apart = Sight.middle b -. Sight.middle a in
  b.at_ms -. a.at_ms <= in_a_row_ms
  && Float.abs (Sv_rules.Goal_route.wrap apart) <= agree_deg

let saw t sight =
  match t.once with
  | Some before when agree before sight ->
      { t with once = Some sight; last = Some sight }
  | Some _ | None -> { t with once = Some sight }

let look t ~camera (m : Effects.measurements) =
  let sight (row : Station_huts.row) =
    Sight.of_box ~camera ~at_ms:m.t_ms row.box
  in
  let t =
    Option.fold ~none:t ~some:(fun row -> saw t (sight row)) (read_huts t m)
  in
  match Grass_edge.line m with
  | Some line -> { t with newest = Some { line; seen_ms = m.t_ms } }
  | None -> t

let last t = t.last
