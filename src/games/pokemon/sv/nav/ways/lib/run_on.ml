module Path = Planned_path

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

(* Degrees between the run and the camera's direction: so far aside a picture
   shows what comes; and the most, as who runs back dodges nothing. *)
let in_view = 30.
let most_aside = 75.

let ahead (pose : Sv_motion.Goal_walk.pose) =
  Path.straight Stays pose ~heading:pose.heading ~for_ms:longest_ms

let path (pose : Sv_motion.Goal_walk.pose) ~course ~free =
  let seen for_ms heading =
    let off = Float.abs (Sv_rules.Goal_route.wrap (heading -. pose.heading)) in
    off <= most_aside && (off <= in_view || for_ms <= runs.shortest)
  in
  let of_length for_ms =
    List.map (fun aside -> course +. aside) asides
    |> List.filter (seen for_ms)
    |> List.map (fun heading -> Path.straight Stays pose ~heading ~for_ms)
    |> List.find_opt free
  in
  List.find_map of_length runs_ms

(* Seconds of running: how far off a place believed may be, and how much more
   for each second counted since; and the room a run on keeps. *)
type counted = { believed : float; each_s : float; room : float }

let counted = { believed = 0.3; each_s = 0.18; room = 0.3 }
let ms_per_s = 1_000.

let free ground ~(runs : Path.runs) ~since_ms path =
  let since_s = since_ms /. ms_per_s in
  let off = Float.hypot counted.believed (counted.each_s *. since_s) in
  let rings = [ 0.; off /. 2.; off ] in
  let clear (run : Path.run) =
    match Ground_room.from_around ground ~rings run.places with
    | here :: around ->
        here >= counted.room
        && List.for_all (fun room -> room >= Ground_room.touches) around
    | [] -> false
  in
  Option.fold ~none:false ~some:clear (runs path)
