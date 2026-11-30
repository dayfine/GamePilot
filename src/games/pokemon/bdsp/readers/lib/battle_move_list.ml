module PB = Switch.Picture_box
module SC = Switch.Solid_color

(* Geometry on console A's 1920x1080 capture of the Latios run
   battle-catch-testing-13 (2026-11-29, test/images/moves/): the rows' PP cells
   span x 1752..1890, their tops at y 612, 729, 846 and 963 (117 apart), each
   87 tall, the number at y top+33..top+63. The cell's band above the number
   and the number's box both stay clear of the cursor's bracket corners
   (x 1880 and over). *)
let frame_width = 1920.
let frame_height = 1080.
let row_pitch = 117

(* A box in pixels of the 1920x1080 frame, [y] its top on row 0. *)
type pixel_box = { x : int; y : int; w : int; h : int }

let box (b : pixel_box) row : Wire.box =
  {
    x = float_of_int b.x /. frame_width;
    y = float_of_int (b.y + (row_pitch * row)) /. frame_height;
    w = float_of_int b.w /. frame_width;
    h = float_of_int b.h /. frame_height;
  }

(* The cell's light band above the number, and the number. *)
let band = { x = 1760; y = 618; w = 112; h = 20 }
let number = { x = 1772; y = 640; w = 108; h = 42 }
let band_box = box band
let number_box = box number
let rows = [ 0; 1; 2; 3 ]
let band_id row = Printf.sprintf "bdsp_move_cell_%d" row
let number_id row = Printf.sprintf "bdsp_move_pp_%d" row

(* The PP number's red at none left, (206..241, 56..113, 58..95) at its core
   on console A: red far over green, green and blue close. Yellow (red near
   green) and orange (green far over blue) do not pass. *)
let pp_red : Wire.Line_shares.test =
  [
    { weights = (1, -1, 0); op = Greater; value = 80 };
    { weights = (0, 1, -1); op = Less; value = 45 };
    { weights = (0, -1, 1); op = Less; value = 45 };
  ]

let band_probe ~picture row =
  Option.map
    (fun box -> Wire.color_stats_probe ~id:(band_id row) ~box ~delivery:Every)
    (PB.clipped ~picture (band_box row))

let number_probe ~picture row =
  Option.bind
    (PB.clipped ~picture (number_box row))
    (fun box ->
      Result.to_option
        (Wire.line_shares_probe ~id:(number_id row) ~box ~delivery:Every
           ~test:pp_red))

(* The Y button's blue square on the move-info badge above the list, left of
   its white Y: (83, 154, 225) on console A. The action menu shows the X
   button's square there instead, the same blue: the PP cells tell them apart
   (the Fight button's red lies where row 0's cell is). The badge keeps a
   white sky or a move's flash behind the cells from reading as the list. *)
let badge_id = "bdsp_move_info_badge"
let badge_box = box { x = 1652; y = 510; w = 11; h = 40 } 0
let badge_shares : Wire.rgb = { r = 0.180; g = 0.333; b = 0.487 }

let badge_probe ~picture =
  Option.map
    (fun box -> Wire.color_stats_probe ~id:badge_id ~box ~delivery:Every)
    (PB.clipped ~picture badge_box)

let probes ~picture =
  Option.to_list (badge_probe ~picture)
  @ List.filter_map (band_probe ~picture) rows
  @ List.filter_map (number_probe ~picture) rows

(* Headroom on the fixtures (test/images/moves/, through the daemon's
   probe_images, every shift of regen_fixture.sh included):
   - a cell's band (248 on console A) adds up to 668 or more with stddevs of
     12.2 or less on the list; the action menu's Fight and Pokémon buttons
     there read 497 or less with stddevs of 58 or more;
   - the badge reads 0.036 or less off its shares on the list, a move's flash
     and a white sky 0.124 or more; the list still fading in reads 0.060 or
     more (a frame read then only delays the reading: the list must also hold
     for a moment, see Battle_catch_steps);
   - row 1's red share at 0/5 is 0.040 or more (0.058 as captured); every
     number not at 0 reads 0.000, but only at 640x360 scaled up (2/5 yellow,
     1/5 orange). The Fight button's red under row 0's box reads 0.71 or more:
     only {!shown} keeps it out.
   TODO(test): a yellow and an orange number at 1920x1080, and another
   game language's list. *)
let band_min_sum = 600.
let band_max_stddev_sum = 30.
let badge_max_distance = 0.048

let light_band m row =
  match SC.stats m (band_id row) with
  | Some s ->
      SC.sum s.mean >= band_min_sum && SC.sum s.stddev <= band_max_stddev_sum
  | None -> false

let badge_min_sum = 300.
let badge_max_stddev_sum = 45.

let blue_badge m =
  match SC.stats m badge_id with
  | Some s ->
      let sum = SC.sum s.mean in
      sum >= badge_min_sum
      && SC.sum s.stddev <= badge_max_stddev_sum
      && SC.distance
           { r = s.mean.r /. sum; g = s.mean.g /. sum; b = s.mean.b /. sum }
           badge_shares
         <= badge_max_distance
  | None -> false

let shown m = blue_badge m && light_band m 0 && light_band m 1

(* Under a quarter of the least 0/5 share. *)
let red_min_share = 0.01

let red_share m row =
  match Effects.probe m (number_id row) with
  | Some (Wire.Line_shares { rows; _ }) when rows <> [] ->
      Some (List.fold_left ( +. ) 0. rows /. float_of_int (List.length rows))
  | _ -> None

let out_of_pp m move_slot =
  let row = move_slot - 1 in
  if row < 0 || row > 3 || not (shown m) then None
  else Option.map (fun share -> share >= red_min_share) (red_share m row)
