type offset = { back : float; right : float }

(* The mean of six flees, by the first place believed after each. *)
let offset = { back = 3.3; right = 1.2 }
let most_off = 2.

let counted (pose : Sv_motion.Goal_walk.pose) =
  let y, x =
    Sv_motion.Plane_frame.(placed (of_pose pose) (-.offset.back, offset.right))
  in
  { pose with x; y }
