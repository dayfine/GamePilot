type plan = {
  town : Fly_towns.town;
  slot : int;
  from_cell : Grid_geometry.Tile_pos.t option;
}

module F = Pokemon_engine.Failure

let menu_drawn_ms = 500

let menu_moves (m : Member_menu_moves.t) =
  String.concat ", " (List.map (Option.value ~default:"?") m.field_moves)

let no_fly slot (m : Member_menu_moves.t) =
  F.cause ~repeats:true "fly_slot_no_fly"
    (Printf.sprintf
       "slot %d's menu lists no FLY (field moves: %s): pass --options \
        fly_slot=N for the member that knows Fly"
       slot
       (if m.field_moves = [] then "none" else menu_moves m))

let menu_unread slot =
  F.cause "fly_menu_unread"
    (Printf.sprintf "slot %d's menu: its field moves were not read" slot)

let fly_row ~slot = function
  | None -> Error (menu_unread slot)
  | Some m -> (
      match Member_menu_moves.row_of m "fly" with
      | Some row -> Ok row
      | None when Member_menu_moves.all_read m -> Error (no_fly slot m)
      | None -> Error (menu_unread slot))

(* The member's menu read once it has finished drawing. *)
let read_member_menu () =
  ignore
    (Menu_input.await_screen ~code:"no_member_menu" "the member's menu"
       Party_actions.member_menu
      : Effects.measurements);
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = menu_drawn_ms } ] : Wire.batch_done);
  Member_menu_moves.read ()

let fly_map_wait_ms = 4000
let member_menu_gone m = not (Party_actions.member_menu m)

(* Indoors ("Can't use that here.") or when the chosen row did not open the
   fly map, the party stays up: its bottom box may be covered by a wide
   message, so the selected slot's orange border counts too. *)
let still_on_party m =
  Frlg_readers.Party_menu.party_menu m
  || Option.is_some (Frlg_readers.Party_menu.selected_slot m)

let unavailable_detail plan =
  Printf.sprintf
    "%s: party still open after FLY (slot %d): the player must be outdoors"
    plan.town.name plan.slot

let ensure_fly_map plan =
  match Effects.read () with
  | Some m when still_on_party m ->
      Menu_input.fail ~repeats:true "fly_unavailable" (unavailable_detail plan)
  | Some _ | None -> ()

let choose_fly ~read_menu plan =
  match fly_row ~slot:plan.slot (read_menu ()) with
  | Ok row -> Party_actions.choose_member_row row ~taken:member_menu_gone
  | Error _ as failed -> Menu_input.raise_error failed

let to_fly_map ~read_menu plan =
  Party_actions.open_party ();
  Party_actions.on_member_menu plan.slot (fun () -> choose_fly ~read_menu plan);
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = fly_map_wait_ms } ]
      : Wire.batch_done);
  ensure_fly_map plan

let press button =
  Wire.press ~hold_ms:Menu_input.button_hold_ms ~cooldown_ms:0 [ button ]

(* The fork's TAKEOFF_TIMEOUT: the fade after the town's A (none: the town
   is not one Fly goes to: not visited, or not on the player's region map), and LANDING_TIMEOUT: the flight and the landing,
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

(* A on the town, the fade watched from the press on: the fly map's fade is
   over in half a second, so a look that starts after it misses it (the
   settle's looks can be 1.4 s apart). *)
let take_off () =
  match Effects.race [ press Wire.A ] ~stop:faded with
  | Stopped _ -> true
  | Finished _ -> (
      match Effects.await ~timeout_ms:takeoff_timeout_ms faded with
      | Holds _ -> true
      | Timeout -> false)

type landing = Landed | Look_again | No_landing

let landing_verdict ~warp_faded ~left ~past_deadline =
  if left || warp_faded then Landed
  else if past_deadline then No_landing
  else Look_again

let remaining_ms deadline = max 0 (int_of_float (deadline -. Effects.now ()))
let warp_window_ms = 10000

(* After the take-off's fade: the departure town back, then the warp's fade
   into the destination, both within [warp_window_ms]. A take-off that saw the
   warp's fade itself finds none, and lands by the changed screen alone. *)
let await_warp_fade () =
  let deadline = Effects.now () +. float_of_int warp_window_ms in
  let clear m = not (faded m) in
  match Effects.await ~timeout_ms:(remaining_ms deadline) clear with
  | Timeout -> false
  | Holds _ -> (
      match Effects.await ~timeout_ms:(remaining_ms deadline) faded with
      | Holds _ -> true
      | Timeout -> false)

let left_departure before =
  match Effects.read () with
  | Some m -> Frlg_readers.Scene_signature.left ~before m
  | None -> false

(* The fork's landing judge, looked at until it holds or the landing's time
   is up: the overworld quiet (the talk settle) and the screen no longer the
   departure town's, whose quiet with the bird over it comes first; or, ours,
   the warp's fade seen ([warp_faded]), as a Fly to the town the player
   stands in lands where it took off. Its facing read has no reader here. *)
let landed ~log town =
  log ("Fly: landed in " ^ town ^ ".");
  Ok ()

let no_landing town =
  fail "fly_no_landing"
    (town ^ ": the screen still shows the departure town, no warp fade")

let rec judge_landing ~log ~deadline ~warp_faded plan before =
  let town = plan.town.Fly_towns.name in
  let settled =
    Scene_readings.settle Talk ~label:("fly to " ^ town) ~battle_ends:false ~log
  in
  let verdict () =
    landing_verdict ~warp_faded ~left:(left_departure before)
      ~past_deadline:(Effects.now () > deadline)
  in
  match Result.map verdict settled with
  | Error _ as e -> e
  | Ok Landed -> landed ~log town
  | Ok No_landing -> no_landing town
  | Ok Look_again -> judge_landing ~log ~deadline ~warp_faded plan before

let fly_from_map ~log plan before =
  ignore
    (Effects.submit (Fly_towns.cursor_presses ?from:plan.from_cell plan.town));
  if take_off () then
    let deadline = Effects.now () +. float_of_int landing_timeout_ms in
    let warp_faded = await_warp_fade () in
    judge_landing ~log ~deadline ~warp_faded plan before
  else
    fail "fly_no_takeoff"
      (Printf.sprintf
         "%s: no fade after the town's A (not visited yet, or the player is \
          not on the %s region map)"
         plan.town.name plan.town.region)

let fly_steps ~log ~read_menu plan =
  let departure = departure () in
  log
    (Printf.sprintf "Fly with slot %d to %s (cell %d, %d)." plan.slot
       plan.town.name plan.town.cell.x plan.town.cell.y);
  match
    (Menu_input.attempt (fun () -> to_fly_map ~read_menu plan), departure)
  with
  | Error cause, _ -> Error cause
  | Ok (), None -> fail "fly_no_landing" "no screen before the Fly"
  | Ok (), Some before -> fly_from_map ~log plan before

let fly ~log ?(read_menu = read_member_menu) plan =
  Effects.with_probes (Menu_input.probes @ Frlg_readers.Scene_signature.probes)
    (fun () -> fly_steps ~log ~read_menu plan)
