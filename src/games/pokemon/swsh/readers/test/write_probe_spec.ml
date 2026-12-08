(* Prints the [subscribe] params of SwSh's readers' probes on the native
   viewport for the daemon's offline [probe_images] tool (regen_fixture.sh):
   the menu readers', with [wooloo] the Wooloo reader's, with [wooloo_mat] the
   mat's, with [hay_bales] the bales', or with [pens] all three; with [y_comm]
   the Y-Comm icon's; with [area_banner] the area-name banner's. With
   [wooloo_board] the count board's dark blobs; with [cup_lane] the
   Stow-on-Side teacup's lane box; with [wooloo_board_gray FILE
   IMAGE] the grey probes of the board's candidates in IMAGE, from FILE, the
   blobs' fixture. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let menus () =
  let open Swsh_readers in
  print
    (Main_menu.probes ~picture:native
    @ Options_menu.probes ~picture:native
    @ Save_screen.probes ~picture:native
    @ Dialog_box.probes ~picture:native
    @ Fade.probes ~picture:native
    @ Battle_menu.probes ~picture:native
    @ Station_menu.probes ~picture:native
    @ New_game_screen.probes ~picture:native
    @ Switch.Number_keyboard.probes ~picture:native)

let () =
  match Sys.argv with
  | [| _; "wooloo" |] ->
      print (Swsh_readers.Wooloo_flock.probes ~picture:native)
  | [| _; "wooloo_mat" |] ->
      print (Swsh_readers.Wooloo_mat.probes ~picture:native)
  | [| _; "y_comm" |] -> print (Swsh_readers.Y_comm_icon.probes ~picture:native)
  | [| _; "area_banner" |] ->
      print (Swsh_readers.Area_banner.probes ~picture:native)
  | [| _; "cup_lane" |] -> print (Swsh_readers.Cup_lane.probes ~picture:native)
  | [| _; "hay_bales" |] ->
      print (Swsh_readers.Hay_bales.probes ~picture:native)
  | [| _; "pens" |] ->
      let open Swsh_readers in
      print
        (Wooloo_flock.probes ~picture:native
        @ Wooloo_mat.probes ~picture:native
        @ Hay_bales.probes ~picture:native)
  | [| _; "wooloo_board" |] ->
      print (Swsh_readers.Wooloo_board.probes ~picture:native)
  | [| _; "wooloo_board_gray"; file; image |] ->
      let probes =
        match Wire.read_image_probes file with
        | Ok images -> Option.value ~default:[] (List.assoc_opt image images)
        | Error e -> failwith e
      in
      let m : Effects.measurements = { seq = 0; t_ms = 0.; probes } in
      print
        (Swsh_readers.Wooloo_board.gray_probes ~picture:native
           (Swsh_readers.Wooloo_board.candidates m))
  | _ -> menus ()
