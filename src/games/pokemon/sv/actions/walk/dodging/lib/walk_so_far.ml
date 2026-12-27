module Belief = Sv_place.Place_belief
module Estimate = Sv_place.Walk_estimate
module Progress = Sv_place.Route_progress
module Landing = Sv_place.Flee_landing
module Sent_sticks = Sv_motion.Sent_sticks

type laid = {
  start_ms : float;
  from : Sv_motion.Goal_walk.pose;
  by_count : bool;
}

type t = {
  asked_ms : float;
  progress : Progress.t;
  placed_ms : float;
  laid : laid option;
  past_ms : float option;
  settled_ms : float option;
}

let start places estimate ~t_ms =
  let began = Sent_sticks.began (Estimate.sticks estimate) in
  let began_ms = Option.value began ~default:t_ms in
  let from = Estimate.at estimate ~t_ms:began_ms in
  {
    asked_ms = began_ms;
    progress = Progress.start ~from:{ x = from.x; y = from.y } places;
    placed_ms = began_ms;
    laid = None;
    past_ms = None;
    settled_ms = None;
  }

(* The first place after a flee is nearer the truth than the landing it would be
   doubted by. *)
let believe t estimate (picture : Belief.picture) =
  let due = Estimate.due estimate ~t_ms:picture.taken_ms in
  if Option.is_some t.settled_ms && Landing.may_be due picture.place then
    (Estimate.take estimate picture, true)
  else
    let estimate, believed = Estimate.look estimate picture in
    (estimate, Option.is_some believed)

let look t estimate (picture : Belief.picture) =
  match believe t estimate picture with
  | estimate, false -> (t, estimate, false)
  | estimate, true ->
      let progress = Progress.moved t.progress picture.place in
      ( { t with progress; placed_ms = picture.taken_ms; settled_ms = None },
        estimate,
        true )

let too_soon t (picture : Belief.picture) =
  picture.taken_ms < Option.value t.settled_ms ~default:t.placed_ms

(* So long the camera comes back from the battle's place to the player: a
   picture shows neither. *)
let eases_ms = 250.

let landed t estimate ~in_battle ~t_ms:now =
  let t_ms =
    Sent_sticks.stood_until (Estimate.sticks estimate) ~from_ms:t.asked_ms
      ~to_ms:now
  in
  let count = Estimate.at estimate ~t_ms in
  let landing =
    Option.fold in_battle ~none:(Landing.counted count)
      ~some:(Landing.seen ~count)
  in
  let place = landing.place and error = landing.off.error in
  ( landing,
    Estimate.set_down estimate ~error ~t_ms place,
    {
      asked_ms = now;
      progress = Progress.set_back t.progress place;
      placed_ms = t_ms;
      laid = None;
      past_ms = None;
      settled_ms = Some (now +. eases_ms);
    } )

let may_change_at_once t =
  let begun laid = { laid with start_ms = Float.neg_infinity } in
  { t with laid = Option.map begun t.laid }
