(* Solid_color: stats lookup, holds, is_solid, is_white, and is_grey (both
   default and overridden thresholds). *)

module SC = Switch.Solid_color

let case name input expectation = { Table_test.name; input; expectation }
let rgb r g b : Wire.rgb = { r; g; b }

let mk_stats (r, g, b) (sr, sg, sb) : SC.stats =
  { mean = rgb r g b; stddev = rgb sr sg sb }

let frame probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let color_probe id (s : SC.stats) =
  (id, Wire.Color_stats { mean = s.mean; stddev = s.stddev })

let check f () = string_of_bool (f ())
let white = mk_stats (200., 200., 200.) (1., 1., 1.)
let dim_white = mk_stats (150., 150., 150.) (1., 1., 1.)
let noisy_white = mk_stats (200., 200., 200.) (6., 6., 6.)
let tinted = mk_stats (250., 150., 150.) (1., 1., 1.)
let red_ratio = rgb 0.6 0.2 0.2
let red_box = mk_stats (180., 60., 60.) (2., 2., 2.)
let black = mk_stats (0., 0., 0.) (0., 0., 0.)
let dark_tinted = mk_stats (40., 10., 10.) (1., 1., 1.)
let mid_grey = mk_stats (60., 60., 60.) (4., 4., 4.)
let noisy_grey = mk_stats (60., 60., 60.) (10., 10., 10.)
let m = frame [ color_probe "box.white" white; color_probe "box.red" red_box ]

let () =
  Table_test.run "solid_color"
    [
      case "holds: true when probe matches predicate"
        (check (fun () -> SC.holds m "box.white" (fun s -> SC.is_white s)))
        "true";
      case "holds: false when probe fails predicate"
        (check (fun () -> SC.holds m "box.red" (fun s -> SC.is_white s)))
        "false";
      case "holds: false when probe is missing"
        (check (fun () -> SC.holds m "box.missing" (fun _ -> true)))
        "false";
      case "is_solid: matching hue within default stddev"
        (check (fun () ->
             SC.is_solid ~ratio:red_ratio ~max_distance:0.05 red_box))
        "true";
      case "is_solid: rejects wrong hue"
        (check (fun () -> SC.is_solid ~ratio:red_ratio ~max_distance:0.05 white))
        "false";
      case "is_solid: rejects zero-sum mean"
        (check (fun () -> SC.is_solid ~ratio:red_ratio ~max_distance:0.5 black))
        "false";
      case "is_solid: custom max_stddev_sum allows noisier box"
        (check (fun () ->
             SC.is_solid ~ratio:(rgb 0.3333 0.3333 0.3333) ~max_distance:0.08
               ~max_stddev_sum:20. noisy_white))
        "true";
      case "is_white: default accepts bright flat neutral"
        (check (fun () -> SC.is_white white))
        "true";
      case "is_white: default rejects dim neutral (< 500)"
        (check (fun () -> SC.is_white dim_white))
        "false";
      case "is_white: lower min_sum accepts dim neutral"
        (check (fun () -> SC.is_white ~min_sum:400. dim_white))
        "true";
      case "is_white: default rejects noisy white (stddev sum 18 > 10)"
        (check (fun () -> SC.is_white noisy_white))
        "false";
      case "is_white: higher max_stddev_sum accepts noisy white"
        (check (fun () -> SC.is_white ~max_stddev_sum:20. noisy_white))
        "true";
      case "is_white: rejects tinted bright box"
        (check (fun () -> SC.is_white tinted))
        "false";
      case "is_grey: accepts mid grey with higher max_stddev_sum"
        (check (fun () ->
             SC.is_grey ~min_sum:100. ~max_sum:300. ~max_stddev_sum:15. mid_grey))
        "true";
      case "is_grey: default stddev limit rejects stddev sum 12"
        (check (fun () -> SC.is_grey ~min_sum:100. ~max_sum:300. mid_grey))
        "false";
      case "is_grey: rejects noisy grey above custom max_stddev_sum"
        (check (fun () ->
             SC.is_grey ~min_sum:100. ~max_sum:300. ~max_stddev_sum:20.
               noisy_grey))
        "false";
      case "is_grey: near-black (< 100) skips hue check"
        (check (fun () -> SC.is_grey ~min_sum:0. ~max_sum:100. dark_tinted))
        "true";
    ]
