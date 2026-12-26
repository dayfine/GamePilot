type offset = { back : float; right : float }

(* The mean of six flees, by the first place believed after each. *)
let offset = { back = 3.3; right = 1.2 }
let most_off = 2.
let half_turn = 180.

let counted (pose : Goal_walk.pose) =
  let angle = pose.heading *. Float.pi /. half_turn in
  {
    pose with
    x = pose.x -. (offset.back *. sin angle) +. (offset.right *. cos angle);
    y = pose.y -. (offset.back *. cos angle) -. (offset.right *. sin angle);
  }
