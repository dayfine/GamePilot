type entry = { user : Fly_user.user; in_save : bool }
type t = (string * entry) list ref

let create () = ref []
let find t move = Option.map (fun e -> e.user) (List.assoc_opt move !t)

let remember t move user =
  t := (move, { user; in_save = false }) :: List.remove_assoc move !t

let saved t = t := List.map (fun (m, e) -> (m, { e with in_save = true })) !t

let named entries =
  String.concat ", "
    (List.map
       (fun (move, e) -> Printf.sprintf "%s slot %d" move e.user.slot)
       entries)

(* Only the entries [keep] holds for, a line naming the others and why. *)
let keep_only ~log ~why t keep =
  let kept, gone = List.partition keep !t in
  if gone <> [] then
    log (Printf.sprintf "Field moves: forgot %s (%s)." (named gone) why);
  t := kept

let forget ~log ~why t = keep_only ~log ~why t (fun _ -> false)

let back_to_save ~log t =
  keep_only ~log ~why:"back to the save" t (fun (_, e) -> e.in_save)

let members_left ~log t = function
  | None -> forget ~log ~why:"members left, slots unknown" t
  | Some [] -> ()
  | Some slots ->
      let first = List.fold_left min max_int slots in
      keep_only ~log ~why:(Printf.sprintf "slot %d left the party" first) t
        (fun (_, e) -> e.user.slot < first)

(* No member's slot or moves change: moving the player, the bag, the Start
   menu's reads, the overworld's field-move prompts, a member joining after
   the last; a deposit tells [members_left] itself. *)
let keeping_actions =
  [
    "fly";
    "ferry";
    "lift_floor";
    "mart";
    "buy_coins";
    "cut_tree";
    "surf";
    "pick_up_item";
    "read_caught";
    "register_item";
    "give_bag_item";
    "pc_withdraw";
    "pc_deposit";
    "redeem_prize_mon";
  ]

let resetting_catches = [ "wild_rng"; "gift_rng"; "static_rng" ]

let after_action ~log t name ~passed =
  match name with
  | "save_game" when passed -> saved t
  | _ when List.mem name keeping_actions || name = "save_game" -> ()
  | "capture" when passed -> ()
  | _ when passed && List.mem name resetting_catches -> back_to_save ~log t
  | _ -> forget ~log ~why:("after " ^ name) t
