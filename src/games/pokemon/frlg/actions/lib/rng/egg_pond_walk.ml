(* Port of the Day Care pond walks of PokemonFRLG_RngNavigation.cpp. *)

(* The fork tilts the left stick; the D-pad held as long walks the same. Its
   Surf start holds the stick down while mashing A. Differs: the game reads A
   only while the player stands still or on a step's centre frame
   (field_control_avatar.c), and Down held into the water bumps without end, so
   A rarely lands: 10 s may bring no Surf question. Here Down is tapped,
   released until the bump ends, then A is tapped alone. *)

module M = Menu_input

type leg = { button : Wire.button; hold_ms : int }

let release_ms = 300
let leg button hold_ms = { button; hold_ms }

(* The fork's holds, in ms. *)
type holds = {
  door_down : int;
  door_right : int;
  door_shore : int;
  man_down : int;
  man_right : int;
  man_shore : int;
  pond_up : int;
  pond_left : int;
  pond_man : int;
}

let ms =
  {
    door_down = 190;
    door_right = 2470;
    door_shore = 380;
    man_down = 380;
    man_right = 1340;
    man_shore = 300;
    pond_up = 1080;
    pond_left = 1300;
    pond_man = 300;
  }

let daycare_to_pond =
  [
    leg Wire.Down ms.door_down;
    leg Wire.Right ms.door_right;
    leg Wire.Down ms.door_shore;
  ]

let daycare_man_to_pond =
  [
    leg Wire.Down ms.man_down;
    leg Wire.Right ms.man_right;
    leg Wire.Down ms.man_shore;
  ]

let pond_to_daycare_man =
  [
    leg Wire.Up ms.pond_up; leg Wire.Left ms.pond_left; leg Wire.Up ms.pond_man;
  ]

let presses legs =
  List.map
    (fun l -> M.hold ~hold_ms:l.hold_ms ~cooldown_ms:release_ms l.button)
    legs

let surf_try_ms = 10000
let tap_ms = 100
let after_surf_mash_ms = 2000

(* A bump into the water is the 32-frame walk in place (533 ms). *)
let after_face_ms = 600
let after_a_ms = 300
let surf_cycle_ms = tap_ms + after_face_ms + tap_ms + after_a_ms

let surf_presses =
  let cycle =
    [
      Wire.press ~hold_ms:tap_ms ~cooldown_ms:after_face_ms [ Wire.Down ];
      Wire.press ~hold_ms:tap_ms ~cooldown_ms:after_a_ms [ Wire.A ];
    ]
  in
  List.concat (List.init (surf_try_ms / surf_cycle_ms) (fun _ -> cycle))

let start_surfing ~log () =
  let raced =
    Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
        Effects.race surf_presses ~stop:Frlg_readers.Dialog.dialog_up)
  in
  match raced with
  | Effects.Stopped _ ->
      log "Started surfing.";
      M.mash Wire.A after_surf_mash_ms;
      true
  | Finished _ ->
      log "Failed to detect surf dialog";
      false

let walk_and_surf ~log legs () =
  log "Walking to the daycare pond...";
  ignore (Effects.submit (presses legs) : Wire.batch_done);
  start_surfing ~log ()

(* held_frame_check and pickup_frame_check: B mashed 5 s back to the
   overworld, then walk_from_pond_to_daycare_man. *)
let summary_exit_mash_ms = 5000

let return_to_man ~log () =
  M.mash Wire.B summary_exit_mash_ms;
  log "Walking to the daycare man...";
  ignore (Effects.submit (presses pond_to_daycare_man) : Wire.batch_done)
