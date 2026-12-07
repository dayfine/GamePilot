module Push = Wooloo_push
module Sweep = Wooloo_sweep

type t = {
  step : int;
  pushes : int;
  sweeps : int;
  cleared : int;
  progress : Wooloo_progress.t;
  walker : Sweep.t;
  previous : Swsh_readers.Wooloo_flock.blob list;
  quiet_goals : int option;
  timing : Wooloo_timing.t;
  pen_end : Wooloo_pen_end.t;
  search : Wooloo_search.t;
  sweep_started_ms : float;
  sweep_wool : int;
  last_wool : int;
  started_ms : float;
}

let start (herd : Swsh_rules.herd) ~now =
  {
    step = 0;
    pushes = 0;
    sweeps = 0;
    cleared = 0;
    progress = Wooloo_progress.start;
    walker =
      Sweep.start ~number:0 ~side:herd.side ~south_wall:herd.south_wall ~lanes:0
        ~lane_ms:herd.lane_ms Sweep.origin;
    previous = [];
    quiet_goals = None;
    timing = Wooloo_timing.start;
    pen_end = Wooloo_pen_end.start;
    search = Wooloo_search.start;
    sweep_started_ms = now;
    sweep_wool = 0;
    last_wool = 0;
    started_ms = now;
  }

let chased st (target : Swsh_readers.Wooloo_flock.blob) (move : Push.move)
    ~moved_ms =
  let pushing = move.kind = Push.Push in
  let at : Push.point = { x = target.x; y = target.y } in
  let heading_deg = move.heading_deg in
  {
    st with
    walker = Sweep.chased st.walker ~heading_deg ~moved_ms;
    pen_end = Wooloo_pen_end.moved st.pen_end ~heading_deg ~moved_ms;
    progress = Wooloo_progress.moved st.progress at ~pushing;
    pushes = (if pushing then st.pushes + 1 else st.pushes);
  }
