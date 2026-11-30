type plan = { town : Fly_towns.town; slot : int }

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
let rec judge_landing ~log ~deadline plan before =
  let town = plan.town.Fly_towns.name in
  match
    Scene_readings.settle Talk ~label:("fly to " ^ town) ~battle_ends:false ~log
  with
  | Error _ as e -> e
  | Ok () when left_departure before ->
      log ("Fly: landed in " ^ town ^ ".");
      Ok ()
  | Ok () when Effects.now () > deadline ->
      fail "fly_no_landing"
        (town ^ ": the screen still shows the departure town")
  | Ok () -> judge_landing ~log ~deadline plan before

let fly_from_map ~log plan before =
  ignore (Effects.submit (Fly_towns.cursor_presses plan.town));
  if take_off () then
    judge_landing ~log
      ~deadline:(Effects.now () +. float_of_int landing_timeout_ms)
      plan before
  else fail "fly_no_takeoff" (plan.town.name ^ ": no fade after the town's A")

let fly_steps ~log ~read_menu plan =
  let departure = departure () in
  log
    (Printf.sprintf "Fly with slot %d to %s (cell %d, %d)." plan.slot
       plan.town.name plan.town.cell.x plan.town.cell.y);
  match (to_fly_map ~read_menu plan, departure) with
  | exception Menu_input.Action_failed cause -> Error cause
  | (), None -> fail "fly_no_landing" "no screen before the Fly"
  | (), Some before -> fly_from_map ~log plan before

let fly ~log ?(read_menu = read_member_menu) plan =
  Effects.with_probes (Menu_input.probes @ Frlg_readers.Scene_signature.probes)
    (fun () -> fly_steps ~log ~read_menu plan)
