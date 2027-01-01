let bottom_id = "sv.tutorial_bottom"
let left_id = "sv.tutorial_left"

let bottom =
  Switch.Native_box.of_fractions
    { left = 0.235; top = 0.87; width = 0.10; height = 0.035 }

let left =
  Switch.Native_box.of_fractions
    { left = 0.230; top = 0.18; width = 0.02; height = 0.72 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:bottom_id bottom
  @ Switch.Box_color.probe ~picture ~id:left_id left

(* The fork's expected colour's shares, SolidColorTest.cpp's default distance and
   the fork's brightness floor. A card's edge is flat; lit grass and sand of
   about its colour are not, so the spread allowed is a third of the fork's.
   White is within the fork's distance of cream; cream's red is 36 above its
   blue, 15 on the least of the colour-shifted cards, and white's is none. *)
type cream = {
  ratio : Wire.rgb;
  max_distance : float;
  max_stddev_sum : float;
  min_sum : float;
  least_red_over_blue : float;
}

let cream =
  {
    ratio = { r = 0.342282; g = 0.342282; b = 0.315436 };
    max_distance = 0.15;
    max_stddev_sum = 40.;
    min_sum = 500.;
    least_red_over_blue = 8.;
  }

let edge_cream m id =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s ->
      Switch.Box_color.is_solid ~ratio:cream.ratio
        ~max_distance:cream.max_distance ~max_stddev_sum:cream.max_stddev_sum s
      && Switch.Solid_color.sum s.mean > cream.min_sum
      && s.mean.r -. s.mean.b >= cream.least_red_over_blue

let shown m = edge_cream m bottom_id && edge_cream m left_id
