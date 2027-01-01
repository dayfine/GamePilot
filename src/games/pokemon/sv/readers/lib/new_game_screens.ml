let looks = 8
let columns = 4
let first_centre_x = 480
let centre_step_x = 320
let top_centre_y = 390
let centre_step_y = 280

let centre look =
  let i = look - 1 in
  ( first_centre_x + (i mod columns * centre_step_x),
    top_centre_y + (i / columns * centre_step_y) )

(* Each from the look's centre. *)
let inside_offset : Switch.Native_box.t = { x = -98; y = 35; w = 8; h = 10 }
let ring_offset : Switch.Native_box.t = { x = -118; y = -15; w = 6; h = 30 }

let from_centre look (o : Switch.Native_box.t) : Switch.Native_box.t =
  let x, y = centre look in
  { o with x = x + o.x; y = y + o.y }

let inside look = from_centre look inside_offset
let ring look = from_centre look ring_offset
let inside_id look = Printf.sprintf "sv.look%d_inside" look
let ring_id look = Printf.sprintf "sv.look%d_ring" look
let ready_rows = 3
let ready_first_top = 230
let ready_row_step = 80
let ready_strip : Switch.Native_box.t = { x = 470; y = 15; w = 70; h = 50 }
let ready_strip_id i = Printf.sprintf "sv.ready_row%d" i
let warning_id = "sv.ready_warning"
let warning_band : Switch.Native_box.t = { x = 55; y = 125; w = 845; h = 45 }

let warning_red : Wire.color_range =
  let red_lo = 200 and channel_max = 255 and others_hi = 120 in
  { min = (red_lo, 0, 0); max = (channel_max, others_hi, others_hi) }

let min_warning_fraction = 0.02

let ready_strip_box i : Switch.Native_box.t =
  {
    ready_strip with
    y = ready_first_top + (i * ready_row_step) + ready_strip.y;
  }

let warning_probe ~picture =
  Option.map
    (fun box ->
      Wire.color_count_probe ~id:warning_id ~box ~delivery:Every
        ~min:warning_red.min ~max:warning_red.max)
    (Switch.Native_box.probe_box ~picture warning_band)

let all_looks = List.init looks (fun i -> i + 1)

let look_probes ~picture l =
  let stats id box = Switch.Box_color.probe ~picture ~id box in
  stats (inside_id l) (inside l) @ stats (ring_id l) (ring l)

let ready_probe ~picture i =
  Switch.Box_color.probe ~picture ~id:(ready_strip_id i) (ready_strip_box i)

let probes ~picture =
  Option.to_list (warning_probe ~picture)
  @ List.concat_map (look_probes ~picture) all_looks
  @ List.concat (List.init ready_rows (ready_probe ~picture))

let read_all m ids =
  let stats = List.filter_map (Switch.Solid_color.stats m) ids in
  if List.length stats = List.length ids then Some stats else None

let look_picker_shown m =
  let all_read ids f =
    Option.fold ~none:false ~some:(List.for_all f) (read_all m ids)
  in
  all_read (List.map inside_id all_looks) Menu_colors.light_grey
  && all_read (List.map ring_id all_looks) (fun ring ->
         not (Menu_colors.light_grey ring))

let highlighted_look m =
  if not (look_picker_shown m) then None
  else
    Option.map
      (fun i -> i + 1)
      (Option.bind
         (read_all m (List.map ring_id all_looks))
         (fun rings -> Menu_colors.only_lit (List.map Menu_colors.row rings)))

let warning_shows m =
  match Effects.probe m warning_id with
  | Some (Wire.Color_count { fraction; _ }) -> fraction >= min_warning_fraction
  | _ -> false

let ready_row m =
  if not (warning_shows m) then None
  else
    Option.bind
      (read_all m (List.init ready_rows ready_strip_id))
      (fun strips -> Menu_colors.only_lit (List.map Menu_colors.row strips))
