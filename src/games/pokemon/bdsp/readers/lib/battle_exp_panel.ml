module PB = Switch.Picture_box
module SC = Switch.Solid_color

type target = {
  id : string;
  box : Wire.box;
  shares : Wire.rgb;
  max_dist : float;
  min_rgb_sum : float;
  max_stddev_sum : float;
}

(* Colours from console A's capture of the panel after the 2026-11-29 Latios
   catch (test/images/catch/exp-panel-latios.png), as channel shares (each
   over r + g + b).

   Headroom, as share distance, on the catch fixtures (through the daemon's
   probe_images, every shift of regen_fixture.sh included): the panel reads
   0.033 or less off the card, 0.024 off the strip and 0.017 off the floor.
   The other screens (the caught dialog, a ball shake, the Electrode lead's
   action menu) read 0.109 or more off the card and 0.174 off the strip; the
   floor's nearest, 0.045, is a white dialog or HUD over the field, whose
   stddev (176 or more, the panel's 22 or less; limit 60) rules it out. The
   card's and strip's limits are under half the nearest other screen and well
   over the panel's own. *)
let card : target =
  {
    id = "bdsp_exp_card";
    box = { x = 0.14; y = 0.075; w = 0.19; h = 0.012 };
    shares = { r = 0.177; g = 0.334; b = 0.489 };
    max_dist = 0.05;
    min_rgb_sum = 350.;
    max_stddev_sum = 120.;
  }

let strip : target =
  {
    id = "bdsp_exp_strip";
    box = { x = 0.362; y = 0.80; w = 0.008; h = 0.15 };
    shares = { r = 0.184; g = 0.387; b = 0.429 };
    max_dist = 0.06;
    min_rgb_sum = 350.;
    max_stddev_sum = 80.;
  }

let floor : target =
  {
    id = "bdsp_exp_floor";
    box = { x = 0.01; y = 0.83; w = 0.29; h = 0.10 };
    shares = { r = 0.291; g = 0.350; b = 0.359 };
    max_dist = 0.035;
    min_rgb_sum = 500.;
    max_stddev_sum = 60.;
  }

let targets = [ card; strip; floor ]

let probes ~picture =
  List.filter_map
    (fun t ->
      Option.map
        (fun box -> Wire.color_stats_probe ~id:t.id ~box ~delivery:Every)
        (PB.clipped ~picture t.box))
    targets

let holds_colour m t =
  match SC.stats m t.id with
  | None -> false
  | Some s ->
      let sum = SC.sum s.mean in
      sum >= t.min_rgb_sum
      && SC.sum s.stddev <= t.max_stddev_sum
      && SC.distance
           { r = s.mean.r /. sum; g = s.mean.g /. sum; b = s.mean.b /. sum }
           t.shares
         <= t.max_dist

let shown m = List.for_all (holds_colour m) targets
