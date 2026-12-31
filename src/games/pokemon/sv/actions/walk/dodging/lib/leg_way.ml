module Estimate = Sv_place.Walk_estimate
module Lead = Sv_ways.Leg_lead
module Lane = Sv_ways.Lane
module Legs = Sv_rules.Route_legs
module Limits = Sv_motion.Loop_limits
module Seen = Sv_ways.Landmarks_seen
module Shown = Sv_ways.Way_shown
module Rock = Sv_ways.Round_rock
module Open = Sv_ways.Open_beside
module Path = Sv_ways.Planned_path
module Walked = Sv_ways.Legs_walked

type read = leg:Legs.leg -> Estimate.t -> Effects.measurements -> Shown.t option
type on_leg = { leg : Legs.leg; came : float; lead : Lead.t; run_ms : float }

(* The leg it went back from, and those ended before it. *)
type lost = { at : Walked.t; before : on_leg list }
type laid = { start_ms : float; from : Sv_motion.Goal_walk.pose }

type t = {
  read : read;
  rock : Rock.t;
  lane : Lane.t;
  opened : Open.t;
  walked : Walked.t;
  seen : Seen.t;
  on_leg : on_leg option;  (** [None] after the last leg's end *)
  ended : on_leg list;  (** the last first *)
  times_back : int;
  lost : lost option;  (** until it is on that leg again *)
  shown_ms : float;  (** when the newest picture read was taken *)
  counted_ms : float option;
      (** until when the leg's time is counted; [None] before the first picture
      *)
  laid : laid option;  (** the stretch given last, taken or not *)
}

let ms_per_s = 1000.

(* The longest leg of the recorded walks takes about 50 s. *)
let longest_leg_ms = 120_000.

(* Each time a leg further back: a leg that ended too early may have taken the
   next with it. *)
let most_times_back = 3

(* A smaller turn waits for the next stretch. *)
let least_turn_deg = 5.

let begin_leg ?seen ~came leg =
  { leg; came; lead = Lead.start ?seen leg ~came; run_ms = 0. }

let on ?seen walked ~came =
  Option.map (begin_leg ?seen ~came) (Walked.leg walked)

let make (route : Legs.t) ~read ~heading =
  let walked = Walked.start route.legs in
  {
    read;
    rock = Rock.start;
    lane = Lane.start;
    opened = Open.start;
    walked;
    seen = Seen.nothing;
    on_leg = on walked ~came:heading;
    ended = [];
    times_back = 0;
    lost = None;
    shown_ms = Float.neg_infinity;
    counted_ms = None;
    laid = None;
  }

let leg t = Option.map (fun on_leg -> on_leg.leg) t.on_leg

(* Where to run on a leg: its way, unless something else leads. *)
let wanted lane on_leg =
  Option.value (Lane.heading lane) ~default:(Lead.heading on_leg.lead)

let in_lane lane { leg; lead; _ } =
  let lane = if Lead.is_turning lead then Lane.turning lane else lane in
  if Lead.leads_alone lead then Lane.leave lane
  else Lane.follow lane leg ~lead:(Lead.heading lead)

let on_the_way t on_leg =
  Option.value
    (Rock.heading t.rock ~at_ms:t.shown_ms)
    ~default:(wanted t.lane on_leg)

let heading t = Option.map (on_the_way t) t.on_leg

let straight (pose : Sv_motion.Goal_walk.pose) ~heading ~for_ms =
  Path.straight Turns pose ~heading ~for_ms:(Float.to_int for_ms)

let opening t (pose : Sv_motion.Goal_walk.pose) =
  let delays = Sv_motion.Loop_delays.on_console in
  let heading = Option.value (heading t) ~default:pose.heading in
  straight pose ~heading ~for_ms:(Limits.of_delays delays).on_one_picture_ms

(* The leg before began too early if what this one leads to is not there. *)
let back t =
  let times_back = t.times_back + 1 in
  let walked = Walked.back t.walked ~by:times_back in
  let lost = Option.value t.lost ~default:{ at = t.walked; before = t.ended } in
  let rec again = function
    | first :: ended when Walked.leg walked = Some first.leg ->
        let on_leg = on walked ~came:first.came in
        let lane = Lane.begin_leg t.lane in
        { t with walked; times_back; lost = Some lost; ended; on_leg; lane }
    | _ :: ended -> again ended
    | [] -> t
  in
  again (Option.to_list t.on_leg @ t.ended)

let begin_next t (look : Shown.t) walked =
  let seen =
    Option.bind (Walked.leg walked) (Seen.lead t.seen ~at_ms:look.at_ms)
  in
  let ended = Option.to_list t.on_leg @ t.ended in
  let came = Option.fold t.on_leg ~none:look.camera ~some:(wanted t.lane) in
  let on_leg = on ?seen walked ~came in
  { t with walked; ended; on_leg; lane = Lane.begin_leg t.lane }

(* The leg it went back from, once what that one leads to shows after all. *)
let found_again t (look : Shown.t) =
  let shows leg = Seen.shows t.seen leg ~at_ms:look.at_ms in
  match t.lost with
  | Some { at; before } when Option.fold ~none:false ~some:shows (Walked.leg at)
    ->
      let t = begin_next t look (Walked.back at ~by:0) in
      Some { t with ended = before; lost = None }
  | Some _ | None -> None

let on_lost_leg t =
  match t.lost with Some { at; _ } -> Walked.leg at = leg t | None -> false

let next_leg t (look : Shown.t) =
  let t = { t with seen = Seen.look t.seen look } in
  let walked = Walked.look t.walked look in
  match (found_again t look, t.on_leg) with
  | Some t, _ -> t
  | None, Some on_leg when Walked.leg walked = Some on_leg.leg ->
      let lead = Lead.look on_leg.lead look in
      let t = { t with walked; on_leg = Some { on_leg with lead } } in
      if Lead.in_vain lead && t.times_back < most_times_back then back t else t
  | None, (Some _ | None) ->
      let t = begin_next t look walked in
      if on_lost_leg t then { t with lost = None } else t

let take_in t (look : Shown.t) =
  let opened = Open.look t.opened look in
  let t = next_leg t look in
  let lane = Lane.look t.lane look in
  let lane = Option.fold t.on_leg ~none:lane ~some:(in_lane lane) in
  let rock =
    match (look.near, t.on_leg) with
    | Some near, Some on_leg ->
        Rock.look t.rock near ~wanted:(wanted lane on_leg)
    | None, _ | _, None -> t.rock
  in
  { t with rock; lane; opened; shown_ms = look.at_ms }

(* On the leg it is on, up to now. *)
let counted t ~t_ms =
  let since_ms = Option.value t.counted_ms ~default:t_ms in
  let longer on_leg =
    { on_leg with run_ms = on_leg.run_ms +. t_ms -. since_ms }
  in
  { t with on_leg = Option.map longer t.on_leg; counted_ms = Some t_ms }

let run t estimate ~t_ms heading : Way_source.answer * t =
  let { Limits.ahead_ms; oldest_ms; on_one_picture_ms; _ } =
    Way_start.limits estimate
  in
  match
    Way_start.find estimate ~from_ms:(t_ms +. ahead_ms)
      ~until_ms:(t_ms +. oldest_ms)
  with
  | None -> (Way_source.camera_still_turns, t)
  | Some start ->
      let start_ms = start.at_ms in
      let stretch =
        Way_source.Path (straight start.pose ~heading ~for_ms:on_one_picture_ms)
      in
      ( Run { stretch; worked_out = { asked_ms = t_ms; start_ms } },
        { t with laid = Some { start_ms; from = start.pose } } )

(* Where the sticks sent so far will have turned the camera: a stretch given may
   not have been taken. *)
let leads_elsewhere estimate ~t_ms heading =
  let { Limits.on_one_picture_ms; _ } = Way_start.limits estimate in
  let then_ = Estimate.at estimate ~t_ms:(t_ms +. on_one_picture_ms) in
  Float.abs (Sv_rules.Goal_route.wrap (heading -. then_.heading))
  >= least_turn_deg

let runs_out estimate ~t_ms =
  let { Limits.runs_out_ms; _ } = Way_start.limits estimate in
  Sv_motion.Sent_sticks.stands_within (Estimate.sticks estimate) ~from_ms:t_ms
    ~ms:runs_out_ms

let waits_to_begin t estimate ~t_ms =
  match t.laid with
  | Some { start_ms; from } ->
      (not (Way_start.is_begun estimate ~t_ms ~at_ms:start_ms))
      && Way_start.holds estimate ~at_ms:start_ms from
  | None -> false

let going_on t estimate ~t_ms : Way_source.answer * t =
  match t.on_leg with
  | None -> (At_the_end, t)
  | Some { leg; run_ms; _ } when run_ms > longest_leg_ms ->
      let s = longest_leg_ms /. ms_per_s in
      (Give_up (Printf.sprintf "the leg %S did not end in %.0f s" leg.name s), t)
  | Some { leg; lead; _ } when Lead.in_vain lead ->
      ( Give_up
          (Printf.sprintf "nothing to see of where the leg %S leads" leg.name),
        t )
  | Some on_leg ->
      let heading = on_the_way t on_leg in
      if waits_to_begin t estimate ~t_ms then (Nothing_new, t)
      else if leads_elsewhere estimate ~t_ms heading || runs_out estimate ~t_ms
      then run t estimate ~t_ms heading
      else (Nothing_new, t)

(* A leg warns of the slopes on it. *)
let on_level_ground t =
  match t.on_leg with
  | Some { leg; _ } -> Option.is_none leg.slope
  | None -> false

let downhill t =
  Option.fold ~none:false
    ~some:(fun { leg; _ } -> leg.Legs.slope = Some Down)
    t.on_leg

let beside t =
  Option.fold ~none:Legs.nothing_beside
    ~some:(fun { leg; _ } ->
      Open.without t.opened ~at_ms:t.shown_ms leg.Legs.beside)
    t.on_leg

let hears t estimate (event : Way_source.event) : Way_source.answer * t =
  let t_ms = Way_source.at_ms event in
  match event with
  | Picture m ->
      let t = counted t ~t_ms in
      let read on_leg = t.read ~leg:on_leg.leg estimate m in
      let t =
        match Option.bind t.on_leg read with
        | Some look when look.at_ms > t.shown_ms -> take_in t look
        | Some _ | None -> t
      in
      going_on t estimate ~t_ms
  | Battle_began _ -> (Nothing_new, t)
  | Fled _ -> (
      (* The battle is not counted. *)
      let t = { t with counted_ms = Some t_ms } in
      match heading t with
      | Some heading -> run t estimate ~t_ms heading
      | None -> (At_the_end, t))

let rec source t ~camera : Way_source.t =
  {
    probes = [];
    on =
      (fun estimate event ->
        let answer, t = hears t estimate event in
        { answer; estimate; next = source t ~camera });
    course = (fun _ ~t_ms:_ -> heading t);
    on_level_ground = (fun _ ~t_ms:_ -> on_level_ground t);
    downhill = downhill t;
    beside = beside t;
    ground = [];
    camera;
  }
