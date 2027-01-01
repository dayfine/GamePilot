module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type op = Deposit | Withdraw

type request = {
  op : op;
  slot : int;
  box : int option;
  if_present : bool;
  species : string option;
}

type game_steps = {
  read_party : unit -> (Room_policy.member list, Failure.cause) result;
  deposit :
    ?boxes:int list ->
    Pc_deposit_steps.target list ->
    (unit, Failure.cause) result;
  withdraw : Pc_withdraw_steps.pick list -> (string list, Failure.cause) result;
}

let int_opt ~where key args =
  match J.find key args with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> Error (where ^ key ^ " must be an integer")

let string_opt ~where key args =
  match J.find key args with
  | None | Some `Null -> Ok None
  | Some (`String s) -> Ok (Some s)
  | Some _ -> Error (where ^ key ^ " must be a string")

let validate_slot ~where op slot =
  match op with
  | Deposit ->
      if slot < 1 || slot > Action_args.party_slots then
        J.error "%sslot is %d, not a party slot (1-%d)." where slot
          Action_args.party_slots
      else Ok ()
  | Withdraw ->
      if slot < 1 || slot > Pc_withdraw_steps.box_slots then
        J.error "%sslot is %d, not a box slot (1-%d)." where slot
          Pc_withdraw_steps.box_slots
      else Ok ()

let validate_box ~where = function
  | None -> Ok ()
  | Some b when b < 1 || b > Pc_box_walk.total_boxes ->
      J.error "%sbox is %d, not 1..%d." where b Pc_box_walk.total_boxes
  | Some _ -> Ok ()

let validate_request ~where req =
  let* () = validate_slot ~where req.op req.slot in
  validate_box ~where req.box

let decode args =
  let where = "pc." in
  let* op_s = J.string ~where "do" args in
  let* op =
    match op_s with
    | "deposit" -> Ok Deposit
    | "withdraw" -> Ok Withdraw
    | other -> Error ("pc.do must be deposit or withdraw, got " ^ other)
  in
  let* slot = J.int ~where "slot" args in
  let* box = int_opt ~where "box" args in
  let* if_present = J.bool_or ~where ~default:false "if_present" args in
  let* species = string_opt ~where "species" args in
  let req = { op; slot; box; if_present; species } in
  let* () = validate_request ~where req in
  Ok req

let run_deposit steps ~log ~party ~last_deposited req =
  let* members = steps.read_party () in
  party :=
    Party_roster.of_list
      (List.map (fun (m : Room_policy.member) -> m.species) members);
  match List.nth_opt members (req.slot - 1) with
  | None when req.if_present ->
      log
        (Printf.sprintf "PC: party has %d member(s), slot %d absent; skipped."
           (List.length members) req.slot);
      Ok ()
  | None ->
      Error
        (Failure.cause "no_member"
           (Printf.sprintf "PC: party slot %d is empty" req.slot))
  | Some m ->
      let target = Pc_deposit_steps.in_slot ~slot:req.slot m.species in
      let boxes = Option.map (fun b -> [ b ]) req.box in
      let* () = steps.deposit ?boxes [ target ] in
      last_deposited := Some m.species;
      party := Deposit_members.after_deposit !party [ target ];
      Ok ()

let run_withdraw steps ~party ~last_deposited req =
  let pick =
    match (req.species, !last_deposited) with
    | Some sp, _ | None, Some sp ->
        Pc_withdraw_steps.of_species ~holding:Anything sp
    | None, None -> Pc_withdraw_steps.any
  in
  let* withdrawn = steps.withdraw [ pick ] in
  party := List.fold_left Party_roster.add !party withdrawn;
  Ok ()

let bad_args detail = Error (Failure.cause ~repeats:true "bad_args" detail)

let run steps ~log ~party ~last_deposited req =
  match validate_request ~where:"pc." req with
  | Error detail -> bad_args detail
  | Ok () -> (
      match req.op with
      | Deposit -> run_deposit steps ~log ~party ~last_deposited req
      | Withdraw -> run_withdraw steps ~party ~last_deposited req)

let skip _ = false

let read_party_species ~log () =
  let read () = Party_summary.read ~log ~read_level:skip ~read_moves:skip () in
  Menu_input.attempt read

let deposit_live ~log ?boxes targets =
  Menu_input.attempt (fun () -> Pc_deposit.deposit_targets ?boxes ~log targets)

let withdraw_live ~log picks =
  Menu_input.attempt (fun () -> Pc_withdraw.withdraw_all ~log picks)

let pc_game_steps ~log : game_steps =
  {
    read_party = read_party_species ~log;
    deposit = deposit_live ~log;
    withdraw = withdraw_live ~log;
  }

let run_live ~log ~party ~last_deposited (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> bad_args e
  | Ok req ->
      let steps = pc_game_steps ~log in
      Effects.with_probes Menu_input.probes (fun () ->
          run steps ~log ~party ~last_deposited req)

let handlers ~log ~party =
  let last_deposited = ref None in
  [ ("pc", run_live ~log ~party ~last_deposited) ]
