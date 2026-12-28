open Sv_readers
open Landmark_reader

type edge = { line : Grass_edge.line; seen_ms : float }

type t = {
  newest : edge option;
  asked : edge option;  (** the one the race's panels are looked for near *)
  once : sight option;  (** the last reading, agreed with or not *)
  last : sight option;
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
      Station_huts.read edge.line m
  | Some _ | None -> None

let agree a b =
  b.at_ms -. a.at_ms <= in_a_row_ms
  && Float.abs (Sv_rules.Goal_route.wrap (b.heading -. a.heading)) <= agree_deg

let saw t sight =
  match t.once with
  | Some before when agree before sight ->
      { t with once = Some sight; last = Some sight }
  | Some _ | None -> { t with once = Some sight }

let look t ~camera (m : Effects.measurements) =
  let sight row =
    {
      heading =
        Sv_rules.Goal_route.wrap (camera +. Station_huts.degrees_right row);
      at_ms = m.t_ms;
    }
  in
  let t =
    Option.fold ~none:t ~some:(fun row -> saw t (sight row)) (read_huts t m)
  in
  match Grass_edge.line m with
  | Some line -> { t with newest = Some { line; seen_ms = m.t_ms } }
  | None -> t

let last t = t.last
