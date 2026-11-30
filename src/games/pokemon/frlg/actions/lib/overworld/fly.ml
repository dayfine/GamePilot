type plan = { town : Fly_towns.town; slot : int; menu_row : int }

let fly_map_wait_ms = 4000
let member_menu_gone m = not (Party_actions.member_menu m)

(* Indoors ("Can't use that here.") or when the chosen row did not open the
   fly map, the party stays up: its bottom box may be covered by a wide
   message, so the selected slot's orange border counts too. *)
let still_on_party m =
  Frlg_readers.Party_menu.party_menu m
  || Option.is_some (Frlg_readers.Party_menu.selected_slot m)

let unavailable_detail (town : Fly_towns.town) where =
  Printf.sprintf
    "%s: party still open after FLY (%s): the player must be outdoors" town.name
    where

let ensure_fly_map town where =
  match Effects.read () with
  | Some m when still_on_party m ->
      Menu_input.fail ~repeats:true "fly_unavailable"
        (unavailable_detail town where)
  | Some _ | None -> ()

(* On the member's menu: FLY's row (SUMMARY 0) chosen, the fly map waited
   out. *)
let fly_row_to_map town ~where row =
  Party_actions.choose_member_row row ~taken:member_menu_gone;
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = fly_map_wait_ms } ]
      : Wire.batch_done);
  ensure_fly_map town where

let to_fly_map plan =
  Party_actions.open_party ();
  Party_actions.on_member_menu plan.slot (fun () ->
      fly_row_to_map plan.town (plan.menu_row - 1)
        ~where:(Printf.sprintf "slot %d, row %d" plan.slot plan.menu_row))

let press button =
  Wire.press ~hold_ms:Menu_input.button_hold_ms ~cooldown_ms:0 [ button ]

(* The fork's TAKEOFF_TIMEOUT: the fade after the town's A (none: the town
   is not one Fly goes to), and LANDING_TIMEOUT: the flight and the landing,
   to the overworld at rest. *)
let takeoff_timeout_ms = 10000
let landing_timeout_ms = 30000

(* The overworld before the party opens: the scene Fly must leave. *)
let departure () =
  match
    Effects.await ~timeout_ms:Menu_input.screen_timeout_ms (fun m ->
        Option.is_some (Frlg_readers.Scene_signature.read m))
  with
  | Holds m -> Frlg_readers.Scene_signature.read m
  | Timeout -> None

let faded m =
  (Frlg_readers.Screen_facts.of_measurements m).fade
  <> Screen_state.Fade.No_fade

let fail code detail = Error (Pokemon_engine.Failure.cause code detail)

let fail_repeating code detail =
  Error (Pokemon_engine.Failure.cause ~repeats:true code detail)

(* A on the town, the fade watched from the press on: the fly map's fade is
   over in half a second, so a look that starts after it misses it (mg-01
   run 1, 2026-11-23: the settle's looks, 1.4 s apart, saw neither black). *)
let take_off () =
  match Effects.race [ press Wire.A ] ~stop:faded with
  | Stopped _ -> true
  | Finished _ -> (
      match Effects.await ~timeout_ms:takeoff_timeout_ms faded with
      | Holds _ -> true
      | Timeout -> false)

let left_departure before =
  match Effects.read () with
  | Some m -> Frlg_readers.Scene_signature.left ~before m
  | None -> false

(* The fork's landing judge (judge_fly_landing()), looked at until it holds
   or the landing's time is up: the overworld quiet (the talk settle) and the
   screen no longer the departure town's, whose quiet with the bird over it
   comes first. Its facing read has no reader here. *)
let rec judge_landing ~log ~deadline (town : Fly_towns.town) before =
  let town_name = town.name in
  match
    Scene_readings.settle Talk ~label:("fly to " ^ town_name) ~battle_ends:false
      ~log
  with
  | Error _ as e -> e
  | Ok () when left_departure before ->
      log ("Fly: landed in " ^ town_name ^ ".");
      Ok ()
  | Ok () when Effects.now () > deadline ->
      fail "fly_no_landing"
        (town_name ^ ": the screen still shows the departure town")
  | Ok () -> judge_landing ~log ~deadline town before

let fly_from_map ~log (town : Fly_towns.town) before =
  ignore (Effects.submit (Fly_towns.cursor_presses town));
  if take_off () then
    judge_landing ~log
      ~deadline:(Effects.now () +. float_of_int landing_timeout_ms)
      town before
  else fail "fly_no_takeoff" (town.name ^ ": no fade after the town's A")

let fly_steps ~log plan =
  let departure = departure () in
  log
    (Printf.sprintf "Fly with slot %d, menu row %d, to %s (cell %d, %d)."
       plan.slot plan.menu_row plan.town.name plan.town.cell.x plan.town.cell.y);
  match (to_fly_map plan, departure) with
  | exception Menu_input.Action_failed cause -> Error cause
  | (), None -> fail "fly_no_landing" "no screen before the Fly"
  | (), Some before -> fly_from_map ~log plan.town before

let fly_probes = Menu_input.probes @ Frlg_readers.Scene_signature.probes

let fly ~log plan =
  Effects.with_probes fly_probes (fun () -> fly_steps ~log plan)

(* FLY from the menu of the member that lists it, the fly map reached. *)
let fly_from_menu town row =
  Menu_input.run (fun () -> fly_row_to_map town ~where:"from its menu" row)

let scanned_failure town = function
  | Field_move_use.Used outcome -> outcome
  | No_member ->
      fail_repeating "fly_no_member"
        (town.Fly_towns.name ^ ": no member's menu lists FLY")
  | Menu_unread ->
      fail "fly_menu_unread"
        (town.name ^ ": no menu read lists FLY, and one was not read")

let fly_scanned_steps ~log ~users town =
  let departure = departure () in
  log
    (Printf.sprintf "Fly with the member that lists it, to %s (cell %d, %d)."
       town.Fly_towns.name town.cell.x town.cell.y);
  let used =
    Field_move_use.use ~log
      (Field_move_use_steps.make ~log)
      users ~move:"fly" ~species:"" ~from_menu:(fly_from_menu town)
  in
  match (scanned_failure town used, departure) with
  | (Error _ as e), _ -> e
  | Ok (), None -> fail "fly_no_landing" "no screen before the Fly"
  | Ok (), Some before -> fly_from_map ~log town before

let fly_any_user ~log ~users town =
  Effects.with_probes (fly_probes @ Frlg_readers.Member_menu.probes) (fun () ->
      fly_scanned_steps ~log ~users town)
