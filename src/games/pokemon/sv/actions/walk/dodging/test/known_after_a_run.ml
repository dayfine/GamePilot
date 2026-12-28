(* What a walk knows after two seconds of running ahead, with what it then sees. *)
open Made_up_walk
module Known = Sv_dodging.Known_on_plane
module Line = Sv_avoid.Line_place
module Planned = Sv_avoid.Planned_dodge

(* It has run ahead from the origin since 0, and got going in 0.1 s. *)
let running = sent ~from_ms:0. [ ahead 60_000 ] standing

let on estimate ~to_ms known =
  Known.moved_on estimate known ~to_ms ~stick:(0., 1.) ~deg:0.

(* Ground known before. *)
let rock = (3., 0.5)

let nothing_seen : Sv_avoid.Things_seen.t =
  { pokemon = []; certain = []; doubtful = []; alert = None; sides = None }

(* Neither looked at nor read. *)
let unread : Sv_avoid.Seen_on_run.t =
  { things = None; ground = None; ground_motion = Sv_avoid.Visual_stall.unread }

let unknown = Sv_avoid.Free_way.not_measured

let room left right : Sv_avoid.Free_way.measured =
  { left_room = Some left; right_room = Some right }

(* A wild one 2 s ahead, a little to the left of the way. *)
let one_ahead = { nothing_seen with certain = [ { ahead = 2.; side = -0.2 } ] }

let after_seeing things =
  let line = Line.start ~length:20. in
  let known =
    on running ~to_ms:2_000.
      (Known.start Sv_motion.Loop_delays.on_console line ~ground:[ rock ]
         ~at_ms:0.)
  in
  let walk = known.walk in
  let ground : Planned.ground =
    { room = unknown; rocks = []; known = known.ground }
  in
  (* Looked at for 400 ms with the player kept at 2 s, for plain numbers. *)
  let look plan t_ms =
    Planned.seen plan ~ground ~walk ~t_ms ~stick:(0., 1.) ~held:0. things
  in
  let later plan = Planned.moved plan ~walk ~dt_ms:200. in
  let plan =
    look (later (look (later (look known.plan 2_000.)) 2_200.)) 2_400.
  in
  Known.with_plan known plan

let seen_nothing = after_seeing nothing_seen

(* The player this far to the right of where it was; left for a negative one. *)
let off by known =
  let side = if by < 0. then -1. else 1. in
  let dt_ms = Float.abs by *. 1_000. in
  Line.moved known.Known.walk ~stick:(side, 0.) ~dt_ms ~deg:0.
  |> Known.with_walk known

(* A Pokémon seen then, 2 s ahead. *)
let after_two_seconds ?(side = -0.5) () =
  after_seeing { nothing_seen with pokemon = [ { ahead = 2.; side } ] }
