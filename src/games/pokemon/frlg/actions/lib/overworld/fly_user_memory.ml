type found = { user : Fly_user.user; in_save : bool }
type t = found option ref

let create () = ref None
let find t = Option.map (fun f -> f.user) !t
let remember t user = t := Some { user; in_save = false }
let saved t = t := Option.map (fun f -> { f with in_save = true }) !t

(* The member, kept only when [keep] holds for it; a line when it goes. *)
let keep_only ~log ~why t keep =
  match !t with
  | Some f when not (keep f) ->
      log (Printf.sprintf "Fly: forgot slot %d (%s)." f.user.slot why);
      t := None
  | Some _ | None -> ()

let forget ~log ~why t = keep_only ~log ~why t (fun _ -> false)

let back_to_save ~log t =
  keep_only ~log ~why:"back to the save" t (fun f -> f.in_save)

let members_left ~log t = function
  | None -> forget ~log ~why:"members left, slots unknown" t
  | Some [] -> ()
  | Some slots ->
      let first = List.fold_left min max_int slots in
      keep_only ~log ~why:(Printf.sprintf "slot %d left the party" first) t
        (fun f -> f.user.slot < first)

let save_action = "save_game"
let capture_action = "capture"

let keeping_actions =
  [
    "fly";
    "ferry";
    "lift_floor";
    "mart";
    "mart_sell";
    "buy_coins";
    "cut_tree";
    "surf";
    "surf_legs";
    "surf_off";
    "pick_up_item";
    "read_caught";
    "register_item";
    "give_bag_item";
    "pc_withdraw";
    "pc_deposit";
    "redeem_prize_mon";
    save_action;
  ]

let resetting_catches = [ "wild_rng"; "gift_rng"; "static_rng" ]
let catching_actions = capture_action :: resetting_catches

let after_action ~log t name ~passed =
  if passed && name = save_action then saved t
  else if List.mem name keeping_actions then ()
  else if passed && name = capture_action then ()
  else if passed && List.mem name resetting_catches then back_to_save ~log t
  else forget ~log ~why:("after " ^ name) t
