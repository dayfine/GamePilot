type game_steps = {
  open_party : unit -> int option;
  open_member_menu : int -> bool;
  read_member_menu : unit -> Member_menu_moves.t option;
  close_member_menu : unit -> bool;
  close : unit -> unit;
}

type 'a used = Used of 'a | No_member | Menu_unread

(* What a member's menu says about the move: listed at a row (the menu
   open), not listed or not read (the menu closed again), or stuck (the
   menu did not open or did not close). *)
type check = Listed of int | Not_listed | Unread | Stuck

let after_close ~log steps slot menu =
  if not (steps.close_member_menu ()) then (
    log (Printf.sprintf "Party: slot %d's menu didn't close." slot);
    Stuck)
  else
    (* A name not read may be the move. *)
    match menu with
    | Some m when Member_menu_moves.all_read m -> Not_listed
    | Some _ | None -> Unread

let check_member_menu ~log steps slot move =
  if not (steps.open_member_menu slot) then (
    log (Printf.sprintf "Party: slot %d's menu didn't open." slot);
    Stuck)
  else
    let menu = steps.read_member_menu () in
    match Option.bind menu (fun m -> Member_menu_moves.row_of m move) with
    | Some row -> Listed row
    | None -> after_close ~log steps slot menu

(* The recorded user's slot, if it is a member's. *)
let recorded_slot ~log users move members =
  match Field_move_users.find (Party_field_moves.users users) move with
  | Some u when u.slot <= members ->
      log
        (Printf.sprintf "Party: %s recorded for slot %d (%s)." move u.slot
           u.species);
      [ u.slot ]
  | Some _ | None -> []

(* The recorded user first, then the others from the lead. *)
let order ~log users move members =
  let recorded = recorded_slot ~log users move members in
  recorded
  @ List.filter
      (fun s -> not (List.mem s recorded))
      (List.init members (fun i -> i + 1))

let none_listed ~log steps users move ~unread =
  steps.close ();
  if unread then (
    log (Printf.sprintf "Party: no menu read lists %s; one wasn't read." move);
    Menu_unread)
  else (
    log (Printf.sprintf "Party: no member's menu lists %s." move);
    Party_field_moves.forget users move;
    No_member)

let listed ~log users ~move ~species ~from_menu slot row =
  log (Printf.sprintf "Party: slot %d lists %s on row %d." slot move (row + 1));
  Party_field_moves.record users ~move ~slot ~species;
  Used (from_menu row)

let stuck steps =
  steps.close ();
  Menu_unread

let rec scan ~log steps users ~move ~species ~from_menu ~unread = function
  | [] -> none_listed ~log steps users move ~unread
  | slot :: rest -> (
      let next = scan ~log steps users ~move ~species ~from_menu in
      match check_member_menu ~log steps slot move with
      | Stuck -> stuck steps
      | Unread -> next ~unread:true rest
      | Not_listed -> next ~unread rest
      | Listed row -> listed ~log users ~move ~species ~from_menu slot row)

let use ~log steps users ~move ~species ~from_menu =
  match steps.open_party () with
  | None ->
      log "Party: the menu didn't open.";
      No_member
  | Some members ->
      scan ~log steps users ~move ~species ~from_menu ~unread:false
        (order ~log users move members)
