open Frlg_readers
module M = Menu_input

(* The step's outcome; its failure logged. *)
let passed ~log step =
  match M.run step with
  | Ok () -> true
  | Error (cause : Pokemon_engine.Failure.cause) ->
      log (Printf.sprintf "Party: %s (%s)." cause.detail cause.code);
      false

(* The party read after the fork's settle, for its empty slots. *)
let open_party ~log () =
  let members = ref 0 in
  let opened () =
    Party_actions.open_party ();
    ignore
      (Effects.submit [ Wire.Wait { wait_ms = Party_actions.party_settle_ms } ]
        : Wire.batch_done);
    members := Option.fold ~none:0 ~some:Party_menu.members (Effects.read ())
  in
  if passed ~log opened && !members > 0 then Some !members else None

let open_member_menu ~log slot =
  passed ~log (fun () ->
      Menu_cursor.choose ~code:"no_member_menu" Menu_cursor.party slot
        ~taken:Party_actions.member_menu)

let on_party m = Party_menu.party_menu m && not (Party_actions.member_menu m)
let close_cooldown_ms = 400
let max_close_presses = 3

let close_member_menu ~log () =
  passed ~log (fun () ->
      M.press_until ~max_presses:max_close_presses ~code:"no_party" "the party"
        Wire.B ~cooldown_ms:close_cooldown_ms on_party)

let close ~log () =
  ignore
    (passed ~log (fun () -> M.close_to_overworld ~label:"field move" ~log)
      : bool)

let make ~log : Field_move_use.game_steps =
  {
    open_party = open_party ~log;
    open_member_menu = open_member_menu ~log;
    read_member_menu = Member_menu_moves.read;
    close_member_menu = close_member_menu ~log;
    close = close ~log;
  }
