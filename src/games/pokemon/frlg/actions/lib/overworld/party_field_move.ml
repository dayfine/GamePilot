(* The member's menu is read slot by slot, B back to the party from each that
   does not list the move; a plan's "slot" reads that one alone. Fly takes its
   member from the run's fly_slot instead. After the move's row, the party
   still open is the game's "Can't use that here."; for Cut at Ruin Valley
   (src/fldeff_cut.c, src/field_specials.c CutMoveOpenDottedHoleDoor) the
   member's picture shows, then the door opens with a bang and no text. *)

module F = Pokemon_engine.Failure
module M = Menu_input
open Json_field

type game_steps = {
  open_party : unit -> (int, F.cause) result;
  open_member_menu : int -> (Member_menu_moves.t option, F.cause) result;
  back_to_party : unit -> (unit, F.cause) result;
  choose_row : int -> (unit, F.cause) result;
  party_still_open : unit -> bool;
  await_field_effect : unit -> (unit, F.cause) result;
}

let upper = String.uppercase_ascii

let menu_unread slot =
  F.cause "field_move_menu_unread"
    (Printf.sprintf "slot %d's menu: its field moves were not read" slot)

let no_user move slots =
  F.cause ~repeats:true "no_field_move_user"
    (Printf.sprintf "no member's menu lists %s (slots %s)" (upper move)
       (String.concat ", " (List.map string_of_int slots)))

let unavailable move slot =
  F.cause ~repeats:true "field_move_unavailable"
    (Printf.sprintf
       "%s from slot %d: the party stayed open (\"Can't use that here.\")"
       (upper move) slot)

(* The move's row chosen; the party gone means the game took it. *)
let take steps ~move slot row =
  Result.bind (steps.choose_row row) (fun () ->
      if steps.party_still_open () then Error (unavailable move slot)
      else Result.map (fun () -> slot) (steps.await_field_effect ()))

(* The move's row on the slot's menu; [None] when every row was read and none
   is the move. *)
let move_row ~move slot = function
  | None -> Error (menu_unread slot)
  | Some menu -> (
      match Member_menu_moves.row_of menu move with
      | Some row -> Ok (Some row)
      | None when Member_menu_moves.all_read menu -> Ok None
      | None -> Error (menu_unread slot))

let menu_row steps ~move slot =
  Result.bind (steps.open_member_menu slot) (move_row ~move slot)

let rec search steps ~move ~tried = function
  | [] -> Error (no_user move (List.rev tried))
  | slot :: rest -> try_slot steps ~move ~tried slot rest

(* The slot's menu: its move's row taken, or B back to the party and on. *)
and try_slot steps ~move ~tried slot rest =
  match menu_row steps ~move slot with
  | Error _ as e -> e
  | Ok (Some row) -> take steps ~move slot row
  | Ok None -> next_slot steps ~move ~tried:(slot :: tried) rest

and next_slot steps ~move ~tried rest =
  Result.bind (steps.back_to_party ()) (fun () ->
      search steps ~move ~tried rest)

let use steps ~move ~slot =
  Result.bind (steps.open_party ()) (fun members ->
      let slots =
        match slot with Some s -> [ s ] | None -> List.init members succ
      in
      search steps ~move ~tried:[] slots)

let max_slot = 6

let slot_of_args ~action args =
  Action_args.decode ~action
    (fun ~where a ->
      if not (has "slot" a) then Ok None
      else
        let* n = int ~where "slot" a in
        if n >= 1 && n <= max_slot then Ok (Some n)
        else error "%sslot %d is not 1 to %d." where n max_slot)
    args

let party_fade_ms = 1500
let wait ms = ignore (Effects.submit [ Wire.Wait { wait_ms = ms } ])

let open_party () =
  Result.bind (M.run Party_actions.open_party) (fun () ->
      match Effects.read () with
      | Some m -> Ok (Frlg_readers.Party_menu.members m)
      | None -> Error (F.cause "no_party" "the party: no frame read"))

let member_menu_drawn () =
  ignore
    (M.await_screen ~code:"no_member_menu" "the member's menu"
       Party_actions.member_menu
      : Effects.measurements);
  wait Fly.menu_drawn_ms

let open_member_menu slot =
  Result.map Member_menu_moves.read
    (M.run (fun () -> Party_actions.on_member_menu slot member_menu_drawn))

let on_party m =
  Frlg_readers.Party_menu.party_menu m && not (Party_actions.member_menu m)

let back_to_party () =
  M.run (fun () ->
      M.press Wire.B;
      ignore (M.await_screen ~code:"no_party" "the party" on_party))

let member_menu_gone m = not (Party_actions.member_menu m)

let choose_row row =
  M.run (fun () -> Party_actions.choose_member_row row ~taken:member_menu_gone)

(* As Fly's check: the party's bottom box may be covered by the wide "Can't
   use that here." message, so the selected slot's orange border counts too. *)
let party_still_open () =
  wait party_fade_ms;
  match Effects.read () with
  | Some m ->
      Frlg_readers.Party_menu.party_menu m
      || Option.is_some (Frlg_readers.Party_menu.selected_slot m)
  | None -> false

let checkpoint_game_steps ~log ~move =
  {
    open_party;
    open_member_menu;
    back_to_party;
    choose_row;
    party_still_open;
    await_field_effect =
      (fun () -> M.run (fun () -> M.settle_back ~label:move ~log));
  }

let use_on_screen ~log ~move slot =
  log (Printf.sprintf "%s from the party menu." (upper move));
  Effects.with_probes (M.probes @ Frlg_readers.Member_menu.probes) (fun () ->
      use (checkpoint_game_steps ~log ~move) ~move ~slot)
  |> Result.map (fun used ->
         log (Printf.sprintf "%s used by slot %d." (upper move) used))

let run ~move (t : Checkpoint_state.t) (_ : Pokemon_engine.Plan.event) args =
  let action = move ^ "_from_party" in
  Result.bind
    (slot_of_args ~action args)
    (use_on_screen ~log:t.config.log ~move)
