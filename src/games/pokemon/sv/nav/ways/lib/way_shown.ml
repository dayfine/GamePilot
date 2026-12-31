type sight = { landmark : string; left : float; right : float }
type walls = { on_left : float option; on_right : float option }

type near = {
  at_ms : float;
  camera : float;
  ways : Sv_ground_shape.Ways_ahead.way list;
  grass : float;
}

type t = {
  at_ms : float;
  camera : float;
  ground : Sv_rules.Route_legs.ground option;
  sights : sight list;
  walls : walls;
  riverbed : float option;
  grass_beyond : float option;
  near : near option;
  gained : float option;
}

let sight_of t landmark =
  List.find_opt (fun s -> String.equal s.landmark landmark) t.sights

let halfway a b = Sv_rules.Goal_route.(wrap (a +. (wrap (b -. a) /. 2.)))
let middle s = halfway s.left s.right
