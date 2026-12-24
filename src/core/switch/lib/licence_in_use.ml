let ok_edge_id = "licence_in_use.ok_edge"
let long_line_id = "licence_in_use.long_line"
let line_above_id = "licence_in_use.line_above"
let beside_id = "licence_in_use.beside"
let below_id = "licence_in_use.below"

type rgb_range = { min : int * int * int; max : int * int * int }

let grey level = (level, level, level)

(* The outline through its pulse, (35, 155, 190) to (151, 250, 248), with room
   for another card's colours; the letters' white down to their blurred edges;
   the game behind, dimmed to a quarter. *)
type colours = {
  outline_r_max : int;
  outline_g_min : int;
  outline_b_min : int;
  letter_min : int;
  dimmed_max : int;
  channel_max : int;
}

let colours =
  {
    outline_r_max = 190;
    outline_g_min = 120;
    outline_b_min = 150;
    letter_min = 140;
    dimmed_max = 100;
    channel_max = 255;
  }

let cyan =
  {
    min = (0, colours.outline_g_min, colours.outline_b_min);
    max = (colours.outline_r_max, colours.channel_max, colours.channel_max);
  }

let white = { min = grey colours.letter_min; max = grey colours.channel_max }
let dark = { min = grey 0; max = grey colours.dimmed_max }

(* Under the OK button's bottom edge; the end of "... for the same software",
   the message's longest line; the same columns on the line above it, which
   ends before them; the screen to the right of the message, and the screen
   between the OK button and the line over the button hints, where a game's own
   cyan floor goes on (Silph Co.'s). *)
let boxes : (string * rgb_range * Wire.box) list =
  [
    (ok_edge_id, cyan, { x = 0.3625; y = 0.8167; w = 0.275; h = 0.0167 });
    (long_line_id, white, { x = 0.725; y = 0.3667; w = 0.0812; h = 0.0417 });
    (line_above_id, white, { x = 0.725; y = 0.3167; w = 0.0812; h = 0.0417 });
    (beside_id, dark, { x = 0.8203; y = 0.1667; w = 0.0703; h = 0.4722 });
    (below_id, dark, { x = 0.3625; y = 0.8472; w = 0.275; h = 0.0333 });
  ]

let probes ~picture =
  List.filter_map
    (fun (id, { min; max }, box) ->
      Option.map
        (fun box -> Wire.color_count_probe ~id ~box ~delivery:Every ~min ~max)
        (Picture_box.whole ~picture box))
    boxes

type shares = {
  ok_edge : float;
  long_line : float;
  line_above : float;
  beside : float;
  below : float;
}

let shares m =
  match List.map (fun (id, _, _) -> Color_share.read m id) boxes with
  | [ Some ok_edge; Some long_line; Some line_above; Some beside; Some below ]
    ->
      Some { ok_edge; long_line; line_above; beside; below }
  | _ -> None

type limits = {
  ok_edge_min : float;
  long_line_min : float;
  long_line_max : float;
  line_above_max : float;
  beside_min : float;
  below_min : float;
}

(* Headroom on the error captures, shifted too (test_licence_in_use): the edge
   reads 0.33 at least, the long line's end 0.14 to 0.20, the line above 0, the
   screen beside it and below the button 1. Silph Co.'s first floor, scrolling
   by its stairs, has every share but the last in range, and 0 there. *)
let limits =
  {
    ok_edge_min = 0.15;
    long_line_min = 0.08;
    long_line_max = 0.35;
    line_above_max = 0.02;
    beside_min = 0.9;
    below_min = 0.9;
  }

let shown m =
  match shares m with
  | Some s ->
      s.ok_edge >= limits.ok_edge_min
      && s.long_line >= limits.long_line_min
      && s.long_line <= limits.long_line_max
      && s.line_above <= limits.line_above_max
      && s.beside >= limits.beside_min
      && s.below >= limits.below_min
  | None -> false

let message =
  "licence_in_use: the Switch suspended the game (error 2819-0042) because it \
   was opened on another system; it is left open, nothing pressed"

let stop_when_shown ~picture f =
  Effects.with_probes (probes ~picture) (fun () ->
      Effects.stop_when (fun m -> if shown m then Some message else None) f)
