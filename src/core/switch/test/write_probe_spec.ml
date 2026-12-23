(* Prints the [subscribe] params for the daemon's offline [probe_images] tool
   (regen_fixture.sh). With no argument: the HOME, close-game popup, online
   check, system error, launch black and no-signal readers' probes, with FireRed's tile colour, on the GBA
   picture. With [no-signal]: the no-signal reader's probes on the whole frame.
   With
   [delete-save]: the delete-save screens' probes on the whole frame, an icon
   probe per game whose template is the PNG file [<key>-icon.png] beside the
   spec. With [keyboard]: the code keyboard's and the number keyboard's probes on
   the whole frame. With [licence-in-use]: the licence reader's probes on the
   GBA picture. *)

let home_probes () =
  let picture = Fire_red_spec.nso_gba_picture in
  Switch.Home_screen.probes ~picture Fire_red_spec.tile
  @ Switch.Close_game_popup.probes ~picture
  @ Switch.Check_online.probes ~picture
  @ Switch.System_error_dialog.probes ~picture
  @ Switch.Black_screen.probes ~picture
  @ Switch.No_signal.probes ~picture

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let delete_save_probes () =
  let module S = Switch.Delete_save_screen in
  List.map
    (fun key -> S.icon_probe { key; icon = key ^ "-icon.png" })
    [ "plza"; "firered" ]
  @ S.colour_probes

let () =
  let probes =
    match Sys.argv with
    | [| _; "delete-save" |] -> delete_save_probes ()
    | [| _; "keyboard" |] ->
        Switch.Code_keyboard.probes
        @ Switch.Number_keyboard.probes ~picture:native
    | [| _; "licence-in-use" |] ->
        Switch.Licence_in_use.probes ~picture:Fire_red_spec.nso_gba_picture
    | [| _; "no-signal" |] -> Switch.No_signal.probes ~picture:native
    | _ -> home_probes ()
  in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))
