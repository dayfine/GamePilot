open Dodge_walk

type heard = {
  due : Next_way.due;
  estimate : Sv_place.Walk_estimate.t;
  walk : state;
}

let on estimate walk event =
  match walk.way with
  | None -> { due = Run_on; estimate; walk }
  | Some way ->
      let { Next_way.due; estimate; next } = Next_way.on way estimate event in
      { due; estimate; walk = { walk with way = Some next } }

(* What its way says to this, with the way after it. *)
let asked walk ~given_whole ask =
  match walk.way with
  | None -> (given_whole, walk)
  | Some way ->
      let said, way = ask way in
      (said, { walk with way = Some way })

let camera estimate walk ~t_ms ~start_ms =
  asked walk ~given_whole:Sv_ways.Path_sticks.As_it_is (fun way ->
      Next_way.camera way estimate ~t_ms ~start_ms)

let camera_meanwhile estimate walk ~t_ms ~start_ms =
  asked walk ~given_whole:Sv_ways.Path_sticks.As_it_is (fun way ->
      Next_way.camera_meanwhile way estimate ~t_ms ~start_ms)

let beside walk =
  Option.fold ~none:Sv_rules.Route_legs.nothing_beside ~some:Next_way.beside
    walk.way

let downhill walk = Option.fold ~none:false ~some:Next_way.downhill walk.way

let course estimate walk ~t_ms =
  Option.bind walk.way (fun way -> Next_way.course way estimate ~t_ms)

let news walk = asked walk ~given_whole:[] Next_way.news
