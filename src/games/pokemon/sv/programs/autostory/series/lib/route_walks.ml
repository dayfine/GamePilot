module Live = Sv_walk_live
module Leg_route = Live.Live_leg_route

type t = {
  picture : Wire.box;
  reader : Live.Place_reader.t option;
  routes : (string * Named_routes.route) list;
  log : string -> unit;
  leg_log : Live.Leg_log.t;  (** of the walks by places *)
  by_legs : Leg_route.t;
}

let huts : (module Live.Landmark_reader.S) = (module Live.Huts_ahead)
let tree : (module Live.Landmark_reader.S) = (module Live.Tree_ahead)

let bare_patch : (module Live.Landmark_reader.S) =
  (module Live.Bare_patch_ahead)

let make ~picture ~reader ~routes ~log =
  {
    picture;
    reader;
    routes;
    log;
    leg_log = Live.Leg_log.make ~picture ~readers:[ huts ] ~log;
    by_legs =
      Leg_route.make ~picture ~readers:[ huts; tree; bare_patch ]
        ~routes:(Named_routes.by_legs routes)
        ~log;
  }

let listeners t =
  let by_places =
    if Option.is_none t.reader then [] else [ Live.Leg_log.listener t.leg_log ]
  in
  by_places @ [ Leg_route.listener t.by_legs ]

let with_way t ~delays ~route play =
  match List.assoc_opt route t.routes with
  | Some (Named_routes.By_legs _) ->
      Leg_route.with_way t.by_legs ~delays ~route play
  | None -> Live.Live_place_route.not_read ~route
  | Some (Named_routes.By_places _) ->
      Live.Live_place_route.with_way ~delays ~picture:t.picture ~reader:t.reader
        ~legs:t.leg_log
        ~routes:(Named_routes.by_places t.routes)
        ~log:t.log ~route play
