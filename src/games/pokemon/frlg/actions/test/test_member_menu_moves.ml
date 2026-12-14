(* A member's menu as read: its field moves from the rows' names, FLY's row,
   and whether every name was read (the fork's PartyMemberMenu). *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

(* A menu of [rows] rows whose rows, counted up from CANCEL, show [names]. *)
let menu ?(switch = true) ~rows names =
  Member_menu_moves.of_rows ~switch ~rows ~name:(fun k ->
      Option.join (List.nth_opt names k))

let moves t () =
  String.concat ", "
    (List.map (Option.value ~default:"?") t.Member_menu_moves.field_moves)

let row t move () =
  Option.fold ~none:"none" ~some:string_of_int (Member_menu_moves.row_of t move)

let read t () = string_of_bool (Member_menu_moves.all_read t)

(* SUMMARY, SURF, STRENGTH, SWITCH, ITEM, CANCEL (mGBA, 2026-11-23). *)
let surf = menu ~rows:6 [ None; None; None; Some "strength"; Some "surf"; None ]
let plain = menu ~rows:4 [ None; None; None; None ]
let unread = menu ~rows:5 [ None; None; None; None; None ]

(* A lone Pidgeotto: SUMMARY, FLY, ITEM, CANCEL, no SWITCH (console B,
   2026-12-13). *)
let alone = menu ~switch:false ~rows:4 [ None; None; Some "fly"; None ]

let () =
  Table_test.run "member_menu_moves"
    [
      case "two field moves, from the top" (moves surf) "surf, strength";
      case "a lone member: FLY with no SWITCH row" (moves alone) "fly";
      case "a lone member: FLY's row" (row alone "fly") "1";
      case "the first field move is row 1" (row surf "surf") "1";
      case "the second is row 2" (row surf "strength") "2";
      case "a move not listed" (row surf "fly") "none";
      case "every name read" (read surf) "true";
      case "four rows: no field move" (moves plain) "";
      case "four rows: nothing to read" (read plain) "true";
      case "a field move's name not read" (moves unread) "?";
      case "a field move's name not read: not all read" (read unread) "false";
      case "a name not read is no move" (row unread "fly") "none";
    ]
