type leg = { heading : float; unseen_ms : float; longest_ms : float }
type view = { edge_below : float option; landmark_right : float option }
type find = { at_ms : float; bearing : float }

type t = {
  leg : leg;
  began_ms : float;
  last_find : find option;
  sure : find option;  (** the last find that the one before bore out *)
}

type lost = Unseen of float | Too_long of float
type ahead = { points : float; tilted : float; run_ms : float }

(* Of the general direction: what lies further off is something else. *)
let within_deg = 35.

(* One find alone may be something that only looks like the landmark. *)
let agree_deg = 6.
let agree_ms = 2000.

type step = { least : float; most : float }

let turn_step = { least = 3.; most = 12. }

let turned by =
  if Float.abs by < turn_step.least then 0.
  else Float.max (-.turn_step.most) (Float.min turn_step.most by)

let start leg ~at_ms = { leg; began_ms = at_ms; last_find = None; sure = None }
let off a b = Sv_rules.Goal_route.wrap (a -. b)

let bears_out find before =
  find.at_ms -. before.at_ms <= agree_ms
  && Float.abs (off find.bearing before.bearing) <= agree_deg

let found t find =
  let sure =
    match t.last_find with
    | Some before when bears_out find before -> Some find
    | _ -> t.sure
  in
  { t with last_find = Some find; sure }

let look t ~at_ms ~points view =
  match view.landmark_right with
  | None -> t
  | Some right ->
      let find = { at_ms; bearing = points +. right } in
      if Float.abs (off find.bearing t.leg.heading) > within_deg then t
      else found t find

let aim t =
  match t.sure with Some find -> find.bearing | None -> t.leg.heading

let lost t ~at_ms =
  let known_ms =
    match t.sure with Some find -> find.at_ms | None -> t.began_ms
  in
  let unseen = at_ms -. known_ms and run = at_ms -. t.began_ms in
  if unseen > t.leg.unseen_ms then Some (Unseen unseen)
  else if run > t.leg.longest_ms then Some (Too_long run)
  else None

let next_moves t view ahead =
  let turn = turned (off (aim t) ahead.points) in
  let tilt, tilt_now =
    match view.edge_below with
    | None -> (0., 0.)
    (* On open ground the edge is as far up as the camera looks down. *)
    | Some below ->
        ( Sv_motion.Camera_level.step ~edge_below:below ~tilted:ahead.tilted,
          -.below )
  in
  Sv_motion.Camera_pushes.while_running Sv_motion.Motion.on_foot
    { turn; tilt; tilt_now } ~run_ms:ahead.run_ms
