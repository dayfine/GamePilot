module World = Meadow_world

type battle = { at_ms : float; with_ : string; leg : string; seen_before : int }

type run = {
  world : World.t;
  avoid : bool;
  lag_frames : int;
  mutable leg : string;
  mutable battles : battle list;
  mutable turns : int;
  mutable near : int;
  mutable near_seen : int;
  mutable false_sightings : int;
  mutable recent : (string * float) list;
  pending : Sv_walk.Dodge_sticks.seen Queue.t;
  noise : Meadow_noise.t;
  mutable held : float;
  mutable steer : Meadow_steering.t;
  mutable follow : Meadow_follow.far option;
  fled_camera : bool;
  reaim : bool;
  curious : bool;
  edges : bool;
  pushed : bool;
  pictures : Meadow_keyframe.picture list;
  mutable keyframe : Meadow_keyframe.probe option;
  mutable dodge_log : string -> unit;
}

let start world ~avoid ?(lag_frames = 3) ?(noise = Meadow_noise.quiet)
    ?(fled_camera = false) ?(reaim = true) ?(curious = true) ?(edges = false)
    ?(pushed = false) ?(pictures = []) () =
  {
    world;
    avoid;
    lag_frames;
    leg = "";
    battles = [];
    turns = 0;
    near = 0;
    near_seen = 0;
    false_sightings = 0;
    recent = [];
    pending = Queue.create ();
    noise;
    held = 0.;
    steer = Meadow_steering.quiet;
    follow = None;
    fled_camera;
    reaim;
    curious;
    edges;
    pushed;
    pictures;
    keyframe = None;
    dodge_log = ignore;
  }
