module Walk = Sv_rules.Walk_args
module Ground_room = Sv_nav.Ground_room

type runs = { longest : int; long : int; short : int; shortest : int }

(* The longest that is free, in ms. After a shorter one than the last the player
   stood a moment before the next. *)
let runs = { longest = 2_000; long = 1_500; short = 1_000; shortest = 800 }
let runs_ms = [ runs.longest; runs.long; runs.short; runs.shortest ]
let longest_ms = runs.longest

type asides = { least : float; less : float; more : float; most : float }

(* Degrees from the walk's direction to either side, the first that is free. *)
let aside = { least = 10.; less = 20.; more = 30.; most = 45. }

let asides =
  let to_either_side by = [ by; -.by ] in
  0.
  :: List.concat_map to_either_side
       [ aside.least; aside.less; aside.more; aside.most ]

(* Degrees between the stick and the camera: so far aside a picture shows what
   comes; and the most, as a stick that points back dodges nothing. *)
let in_view = 30.
let most_aside = 75.

let run hold_ms degrees : Walk.stick_move =
  let x, y = Sv_nav.Aimed_stick.toward degrees in
  { x; y; right_stick = (0., 0.); hold_ms; jump = false; dash = false }

let ahead () = [ run longest_ms 0. ]

(* Seconds of running: so far ahead a place gives a direction. *)
let far_ahead = 100.
let half_turn = 180.

let far_on ~before (pose : Sv_nav.Goal_walk.pose) heading =
  let angle = heading *. Float.pi /. half_turn in
  let far : Sv_rules.Goal_route.point =
    {
      x = pose.x +. (far_ahead *. sin angle);
      y = pose.y +. (far_ahead *. cos angle);
    }
  in
  Result.value
    (Sv_nav.Walk_aim.through ~before pose [ far ])
    ~default:(ahead ())

let moves ~camera ~course ~free =
  let seen hold_ms degrees =
    Float.abs degrees <= most_aside
    && (Float.abs degrees <= in_view || hold_ms <= runs.shortest)
  in
  let of_length hold_ms =
    List.map
      (fun aside -> Sv_rules.Goal_route.wrap (course +. aside -. camera))
      asides
    |> List.filter (seen hold_ms)
    |> List.map (fun degrees -> [ run hold_ms degrees ])
    |> List.find_opt free
  in
  List.find_map of_length runs_ms

(* Seconds of running: how far off a place believed may be, and how much more
   for each second counted since; and the room a run on keeps. *)
type counted = { believed : float; each_s : float; room : float }

let counted = { believed = 0.3; each_s = 0.18; room = 0.3 }
let ms_per_s = 1_000.

let free ground ~before ~since_ms pose moves =
  let since_s = since_ms /. ms_per_s in
  let off = Float.hypot counted.believed (counted.each_s *. since_s) in
  let rings = [ 0.; off /. 2.; off ] in
  match Ground_room.from_around ground ~before ~rings pose moves with
  | here :: around ->
      here >= counted.room
      && List.for_all (fun room -> room >= Ground_room.touches) around
  | [] -> false
