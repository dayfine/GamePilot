module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type request = {
  op : [ `Deposit | `Withdraw ];
  slot : int;
  if_present : bool;
  species : string option;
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

let decode args =
  let where = "pc." in
  let* op_s = J.string ~where "do" args in
  let* op =
    match op_s with
    | "deposit" -> Ok `Deposit
    | "withdraw" -> Ok `Withdraw
    | other -> Error ("pc.do must be deposit or withdraw, got " ^ other)
  in
  let* slot = J.int ~where "slot" args in
  let* _box = int_opt ~where "box" args in
  let* if_present = J.bool_or ~where ~default:false "if_present" args in
  let* species = string_opt ~where "species" args in
  Ok { op; slot; if_present; species }

let read_party_species ~log () =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()

let run_deposit ~log ~party ~last_deposited req () =
  let members = read_party_species ~log () in
  party :=
    Party_roster.of_list
      (List.map (fun (m : Room_policy.member) -> m.species) members);
  match List.nth_opt members (req.slot - 1) with
  | None when req.if_present ->
      log
        (Printf.sprintf "PC: party has %d member(s), slot %d absent; skipped."
           (List.length members) req.slot)
  | None ->
      Menu_input.fail "no_member"
        (Printf.sprintf "PC: party slot %d is empty" req.slot)
  | Some m ->
      let target = Pc_deposit_steps.in_slot ~slot:req.slot m.species in
      Pc_deposit.deposit_targets ~log [ target ];
      last_deposited := Some m.species;
      party := Party_roster.remove !party m.species

let run_withdraw ~log ~party ~last_deposited req () =
  let pick =
    match (req.species, !last_deposited) with
    | Some sp, _ | None, Some sp ->
        Pc_withdraw_steps.of_species ~holding:Anything sp
    | None, None -> Pc_withdraw_steps.any
  in
  let withdrawn = Pc_withdraw.withdraw_all ~log [ pick ] in
  party := List.fold_left Party_roster.add !party withdrawn

let run ~log ~party ~last_deposited (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req -> (
      match req.op with
      | `Deposit -> Menu_input.run (run_deposit ~log ~party ~last_deposited req)
      | `Withdraw ->
          Menu_input.run (run_withdraw ~log ~party ~last_deposited req))

let handlers ~log ~party =
  let last_deposited = ref None in
  [ ("pc", run ~log ~party ~last_deposited) ]
