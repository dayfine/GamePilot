(* One move from the game's box into HOME's (Box_moves), on a scripted box
   screen (Scripted_boxes) whose screens are console B's captures of the BDSP
   banking run: box 152, its first empty slot left to right row 4, column 4
   (the capture after banking has it filled and the game's first row empty).
   The console counts the presses: six Rights put the cursor on the game's
   first slot, Y there picks it up, Y after the move's Downs and Lefts drops
   it, Ups and Lefts back put the cursor on HOME's first slot. *)

open Pokemon_home
module S = Scripted_boxes

let move ?(boxes = [ 152 ]) ?(fallback = []) ?(scan = None) ?(box = 1)
    ?(row = 0) ?(col = 0) () : Box_moves.t =
  {
    name = "Turtwig";
    source = { box; row; col };
    destination = { boxes; fallback; scan; order = Left_to_right };
  }

let synth_icon seed =
  String.init (Box_icon.width * Box_icon.height) (fun i ->
      Char.chr (((i * seed) + (i / Box_icon.width * 7)) land 0xff))

let synth_window icon =
  let pad = String.make (Box_icon.bob * Box_icon.width) '\x00' in
  pad ^ icon ^ pad

let home_slot_probes ~occupied_icons : Effects.measurements =
  let empty_color =
    Wire.Color_stats
      {
        mean = { r = 220.; g = 220.; b = 220. };
        stddev = { r = 1.; g = 1.; b = 1. };
      }
  in
  let full_color =
    Wire.Color_stats
      {
        mean = { r = 100.; g = 100.; b = 100. };
        stddev = { r = 40.; g = 40.; b = 40. };
      }
  in
  let slots = Box_view.all_slots Home_box in
  let probes =
    List.concat_map
      (fun (s : Box_view.slot) ->
        let idx = (s.row * Box_view.columns) + s.col in
        let color_id = Printf.sprintf "home.slot.home.%d.%d" s.row s.col in
        let icon_id = Printf.sprintf "home.icon.%d.%d" s.row s.col in
        match List.assoc_opt idx occupied_icons with
        | None -> [ (color_id, empty_color) ]
        | Some icon ->
            [
              (color_id, full_color);
              ( icon_id,
                Wire.Gray_pixels
                  {
                    width = Box_icon.width;
                    height = Box_icon.window_height;
                    pixels = synth_window icon;
                  } );
            ])
      slots
  in
  { Wire.seq = 1; t_ms = 0.; probes }

(* The console: three Lefts after the drop bring the cursor home. *)
let console ~drops () =
  let rights = ref 0 and held = ref false and lefts = ref 0 in
  fun (t : S.t) (b : Wire.button) ->
    match (b, t.screen) with
    | Wire.Right, S.Before ->
        incr rights;
        if !rights = 6 then t.screen <- S.Before_on_game 0
    | Wire.Y, S.Before_on_game _ when not !held -> held := true
    | Wire.Y, S.Before_on_game _ when drops -> t.screen <- S.After
    | Wire.Left, S.After ->
        incr lefts;
        if !lefts = 3 then t.screen <- S.After_home_first
    | _ -> ()

let error_text (e : Box_moves.move_error) =
  let hold = if e.holding then " [holding]" else "" in
  "error" ^ hold ^ ": " ^ e.message

let run ?(drops = true) start m () =
  S.play ~start (console ~drops ()) (fun () ->
      match Box_moves.run ~log:ignore m with
      | Ok () -> "ok"
      | Error e -> error_text e)

let case name input expectation : Table_test.case = { name; input; expectation }

let () =
  Table_test.run "box_moves"
    [
      case "into box 152's first empty slot, left to right"
        (run S.Before (move ()))
        "ok; Right x6, Y, Down x3, Left x3, Y, Up x3, Left x3; ends on after, \
         cursor on HOME's first slot";
      case "fallback box used when primary list is empty"
        (run S.Before (move ~boxes:[] ~fallback:[ 152 ] ()))
        "ok; Right x6, Y, Down x3, Left x3, Y, Up x3, Left x3; ends on after, \
         cursor on HOME's first slot";
      case "the drop does not land: holding error, nothing more pressed"
        (run ~drops:false S.Before (move ()))
        "error [holding]: Turtwig did not land in HOME box 152, row 4 column \
         4; Pokémon HOME left open, unsaved; Right x6, Y, Down x3, Left x3, Y; \
         ends on before, cursor on game slot 0";
      case "no Pokémon in the game's slot: non-holding error, nothing pressed"
        (run S.After_home_first (move ()))
        "error: no Pokémon in the game's box row 1 column 1 for Turtwig; no \
         press; ends on after, cursor on HOME's first slot";
      case "the cursor not on HOME's first slot: non-holding error"
        (run S.After (move ()))
        "error: the cursor is not on HOME's box row 1 column 1; no press; ends \
         on after";
      case "unsupported game box rejected before pressing anything"
        (run S.Before (move ~box:2 ()))
        "error: Turtwig: game box 2 is not supported (box 1 only); no press; \
         ends on before";
      case "box_matches_source: empty HOME box always matches"
        (fun () ->
          let src = synth_icon 13 in
          let m = home_slot_probes ~occupied_icons:[] in
          string_of_bool (Box_moves.box_matches_source ~source_icon:src m))
        "true";
      case "box_matches_source: HOME box with only matching species matches"
        (fun () ->
          let src = synth_icon 13 in
          let m = home_slot_probes ~occupied_icons:[ (0, src); (5, src) ] in
          string_of_bool (Box_moves.box_matches_source ~source_icon:src m))
        "true";
      case
        "box_matches_source: HOME box with a different species does not match"
        (fun () ->
          let src = synth_icon 13 and other = synth_icon 53 in
          let m = home_slot_probes ~occupied_icons:[ (0, src); (5, other) ] in
          string_of_bool (Box_moves.box_matches_source ~source_icon:src m))
        "false";
    ]
