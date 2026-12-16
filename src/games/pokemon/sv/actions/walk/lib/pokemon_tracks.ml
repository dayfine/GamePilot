type track = {
  along : float;
  across : float;
  hits : int;
  unseen_ms : float;
  moving : float * float;
  was : float * float;
  was_ms : float;
  timed : bool;
}

let ms_per_s = 1000.

let standing ~along ~across ~hits =
  {
    along;
    across;
    hits;
    unseen_ms = 0.;
    moving = (0., 0.);
    was = (along, across);
    was_ms = 0.;
    timed = false;
  }

(* A track is believed after three sightings: a friend or an item is taken
   for a Pokémon in a frame now and then, seldom three times running. *)
let confirm_hits = 3
let confirmed track = track.hits >= confirm_hits

type memory = {
  same_within : float;  (** a sighting this near a track is that Pokémon *)
  confirm_within_ms : float;  (** a first sighting not repeated: a stray blob *)
  forget_in_view_ms : float;  (** unseen where the camera shows it *)
  forget_out_of_view_ms : float;  (** unseen beside or behind the player *)
  forget_behind : float;  (** passed by this much *)
  speed_over_ms : float;  (** over less, the readings' noise beats its walk *)
  max_speed : float;
}

let memory =
  {
    same_within = 0.9;
    confirm_within_ms = 300.;
    forget_in_view_ms = 500.;
    forget_out_of_view_ms = 5000.;
    forget_behind = 3.5;
    speed_over_ms = 400.;
    max_speed = 1.5;
  }

(* Half the camera's view across, as a slope, and the nearest it shows ahead,
   with a margin for a Pokémon cut by the frame's side. *)
let view_slope = 0.55
let view_from = 0.8

let in_view (gone, off_line) track =
  let ahead = track.along -. gone and side = track.across -. off_line in
  ahead > view_from && Float.abs side < ahead *. view_slope

let clamp ~most v = Float.max (-.most) (Float.min most v)

let drift ~dt_ms track =
  let va, vc = track.moving in
  {
    track with
    along = track.along +. (va *. dt_ms /. ms_per_s);
    across = track.across +. (vc *. dt_ms /. ms_per_s);
    unseen_ms = track.unseen_ms +. dt_ms;
    was_ms = track.was_ms +. dt_ms;
  }

let forget_after walk track =
  if not (confirmed track) then memory.confirm_within_ms
  else if in_view walk track then memory.forget_in_view_ms
  else memory.forget_out_of_view_ms

let keep ((gone, _) as walk) track =
  track.along -. gone >= -.memory.forget_behind
  && track.unseen_ms <= forget_after walk track

let moved ~walk ~dt_ms tracks =
  List.filter (keep walk) (List.map (drift ~dt_ms) tracks)

(* The first measure of speed whole, the later ones averaged in. *)
let timed_again track ~along ~across seen =
  let per_s d = clamp ~most:memory.max_speed (d /. track.was_ms *. ms_per_s) in
  let va, vc = track.moving and wa, wc = track.was in
  let mix v w = if track.timed then (v +. w) /. 2. else w in
  {
    seen with
    moving = (mix va (per_s (along -. wa)), mix vc (per_s (across -. wc)));
    was = (along, across);
    was_ms = 0.;
    timed = true;
  }

let seen_again track ~along ~across =
  let seen =
    { track with along; across; hits = track.hits + 1; unseen_ms = 0. }
  in
  if track.was_ms < memory.speed_over_ms then seen
  else timed_again track ~along ~across seen

let place (tracks, fresh) (along, across) =
  let near track =
    Float.hypot (track.along -. along) (track.across -. across)
    <= memory.same_within
  in
  match List.partition near tracks with
  | track :: also, rest ->
      (rest @ also, seen_again track ~along ~across :: fresh)
  | [], rest -> (rest, standing ~along ~across ~hits:1 :: fresh)

let seen tracks places =
  let old, fresh = List.fold_left place (tracks, []) places in
  fresh @ old
