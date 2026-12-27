module Check = Place_check

type off = { usually : float list; rarely : float list; error : float }
type t = { place : Sv_motion.Goal_walk.pose; off : off }

(* By the first places believed after recorded flees. *)
type spread = { short : float; middle : float; long : float }

let spread { short; middle; long } = [ short; middle; long ]
let usually_off_the_count = spread { short = 0.; middle = 0.53; long = 1.05 }
let farthest_off_the_count = 3.6
let rarely_off_the_count = [ 2.; farthest_off_the_count ]
let usually_off_the_battle = spread { short = 0.8; middle = 0.95; long = 1.1 }
let far_off_the_battle = 1.5
let rarely_off_the_battle = [ far_off_the_battle ]

let off_the_count =
  { usually = usually_off_the_count; rarely = rarely_off_the_count; error = 2. }

let off_the_battle =
  {
    usually = usually_off_the_battle;
    rarely = rarely_off_the_battle;
    error = far_off_the_battle;
  }

type offset = { back : float; right : float }

(* The mean of six flees, by the first place believed after each. *)
let offset = { back = 3.3; right = 1.2 }

let counted (pose : Sv_motion.Goal_walk.pose) =
  let y, x =
    Sv_motion.Plane_frame.(placed (of_pose pose) (-.offset.back, offset.right))
  in
  { place = { pose with x; y }; off = off_the_count }

(* The count is up to four seconds off as a battle opens. *)
let near_the_count : Check.near = { apart = 6.; turned = 30. }

let seen ~count place =
  let counted = counted count in
  if Check.is_near near_the_count counted.place place then
    { place; off = off_the_battle }
  else counted

let near_the_landing : Check.near = { apart = 3.; turned = 8. }
let may_be landing place = Check.is_near near_the_landing landing place
