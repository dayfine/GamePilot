(* Made-up looks at the ground beside a walk, and at how the picture moves. *)

(* The shares of ground to run on in the three parts of the view. *)
let reading ?(left_hazard = false) ?(right_hazard = false) left center right :
    Sv_avoid.Ground_centering.reading =
  {
    left_walkable = left;
    center_walkable = center;
    right_walkable = right;
    left_hazard;
    right_hazard;
    player_anchor = 1.;
  }

(* Only the right is clear. *)
let open_right = reading 0.1 0.2 0.9

(* The picture's motion, read on the left alone: the ground stands still. *)
let stands : Sv_avoid.Visual_stall.bands =
  { left = Some { speed_per_s = 0.; response = 1. }; right = None }
