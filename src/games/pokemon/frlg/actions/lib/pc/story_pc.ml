module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type request = {
  op : [ `Deposit | `Withdraw ];
  slot : int;
  box : int;
  if_present : bool;
}

let int_opt ~where key args =
  match J.find key args with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> Error (where ^ key ^ " must be an integer")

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
  let* box = int_opt ~where "box" args in
  let* if_present = J.bool_or ~where ~default:false "if_present" args in
  Ok { op; slot; box = Option.value box ~default:1; if_present }

let read_party_species ~log () =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()

let run_deposit ~log ~party req () =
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
      if req.box = 1 then (
        Pc_deposit.deposit_targets ~log [ target ];
        party := Party_roster.remove !party m.species)
      else
        let steps = Move_pokemon.screen_game_steps ~log in
        let dst : Living_dex_plan.slot = { box = req.box; pos = 0 } in
        Menu_input.raise_error
          (Result.map ignore (Party_to_box.run ~log steps target dst));
        party := Party_roster.remove !party m.species

let run_withdraw ~log ~party _req () =
  let withdrawn = Pc_withdraw.withdraw_all ~log [ Pc_withdraw_steps.any ] in
  party := List.fold_left Party_roster.add !party withdrawn

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req -> (
      match req.op with
      | `Deposit -> Menu_input.run (run_deposit ~log ~party req)
      | `Withdraw -> Menu_input.run (run_withdraw ~log ~party req))

let handlers ~log ~party = [ ("pc", run ~log ~party) ]
