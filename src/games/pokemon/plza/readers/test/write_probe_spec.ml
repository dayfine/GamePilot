(* Prints the [subscribe] params of every PLZA reader's probes on the native
   viewport, for the daemon's offline [probe_images] tool (regen_fixture.sh),
   each blob template named by its file in assets/templates, which the script
   copies beside the spec. With [--no-minimap], the minimap's 148 cells are
   left out: the shifted fixture (nine shifts of every frame) stays under
   GitHub's 50 MB warning without them, and the minimap scales each channel to
   its reference before comparing, which a colour shift mostly cancels.

   With [--second FIXTURE DIR], it writes instead, for each frame of the
   fixture, DIR/<folder>/<frame>.json (DIR/<shift>/<folder>/<frame>.json for
   a shifted frame): the probes a two-frame read subscribes
   from what that frame shows, the party bars' made from its cards
   ({!Plza_readers.Party_slots.bar_probes}) and the caught mark's from its
   plate's bar ({!Plza_readers.Lock_plate.mark_probes}).

   With [--intro], only the new game's readers' probes
   ({!Plza_readers.Switch_home_tile}, its title template named by the file
   beside the spec, {!Plza_readers.Intro_screens},
   {!Switch.Keyboard_typing} and {!Plza_readers.Confirm_choices}), for
   fixtures/intro/intro.probes.jsonl.

   With [--scenes] (and optional [--no-minimap]), the deduplicated union of
   the story, confirm-choices, intro-screens and keyboard-typing probes, for
   fixtures/scenes.probes.jsonl and fixtures/<theme>.shifted.probes.jsonl.

   With [--gifts LANGUAGE], only the Mystery Gift steps' readers' probes
   ({!Plza_readers.Main_menu_row}, {!Plza_readers.Mystery_gift_screen}, the
   Boxes', their cell's and their box title's, the SAVE dialog's, the info
   card's), the gift's name matched by its
   template in that language (gift-name-vivillon-poke-ball-<language>.png, copied beside
   the spec): en for fixtures/gifts/gifts.probes.jsonl, fr, ja and zh-Hans
   for fixtures/gifts/gifts.<language>.probes.jsonl. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let no_minimap = Array.mem "--no-minimap" Sys.argv

let kept (p : Wire.probe_spec) =
  not (no_minimap && String.starts_with ~prefix:"minimap." p.id)

let params probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request)

let second_probes m =
  let open Plza_readers in
  Option.fold ~none:[]
    ~some:(Party_slots.bar_probes ~picture:native)
    (Party_slots.cards m)
  @ Option.fold ~none:[]
      ~some:(Lock_plate.mark_probes ~picture:native)
      (Lock_plate.bar m)

let write_second_spec dir (path, probes) =
  match second_probes { seq = 1; t_ms = 0.; probes } with
  | [] -> ()
  | second ->
      let out =
        Filename.concat dir (Filename.remove_extension path ^ ".json")
      in
      let rec make_folder folder =
        if not (Sys.file_exists folder) then (
          make_folder (Filename.dirname folder);
          (* "DIR/." exists once DIR does. *)
          if not (Sys.file_exists folder) then Sys.mkdir folder 0o755)
      in
      make_folder (Filename.dirname out);
      Out_channel.with_open_text out (fun oc ->
          output_string oc (params second))

let dedup_probes probes =
  let seen = Hashtbl.create (List.length probes) in
  List.filter
    (fun (p : Wire.probe_spec) ->
      if Hashtbl.mem seen p.id then false
      else (
        Hashtbl.replace seen p.id ();
        true))
    probes

let scenes_probes () =
  let assets = Plza_readers.Blob_assets.file_names in
  dedup_probes
    (Plza_readers.Story_screen.probes ~picture:native ~assets
    @ Plza_readers.Confirm_choices.probes ~picture:native
    @ Plza_readers.Intro_screens.probes ~picture:native
    @ Switch.Keyboard_typing.probes)
  |> List.filter kept

let () =
  match Array.to_list Sys.argv with
  | [ _; "--second"; fixture; dir ] ->
      List.iter (write_second_spec dir)
        (Image_probe_fixtures.read_image_probes fixture)
  | [ _; "--scenes" ] | [ _; "--scenes"; "--no-minimap" ] ->
      print_endline (params (scenes_probes ()))
  | [ _; "--intro" ] ->
      print_endline
        (params
           (Plza_readers.Switch_home_tile.probes
              ~title:
                (Filename.basename Plza_readers.Switch_home_tile.title_template)
           @ Plza_readers.Intro_screens.probes ~picture:native
           @ Switch.Keyboard_typing.probes
           @ Plza_readers.Confirm_choices.probes ~picture:native))
  | [ _; "--gifts"; language ] ->
      print_endline
        (params
           (Plza_readers.Main_menu_row.probes ~picture:native
              ~assets:Plza_readers.Blob_assets.file_names
           @ Plza_readers.Boxes_screen.probes ~picture:native
           @ Plza_readers.Box_cell.probes ~picture:native
           @ Plza_readers.Box_title.probes ~picture:native
           @ Plza_readers.Info_card.probes ~picture:native
           @ Plza_readers.Save_dialog.probes ~picture:native
           @ Plza_readers.Mystery_gift_screen.probes ~picture:native
               ~gift_name:
                 (Some
                    (Printf.sprintf "gift-name-vivillon-poke-ball-%s.png"
                       language))))
  | _ ->
      let assets = Plza_readers.Blob_assets.file_names in
      print_endline
        (params
           (List.filter kept
              (Plza_readers.Story_screen.probes ~picture:native ~assets
              @ Plza_readers.Confirm_choices.probes ~picture:native)))
