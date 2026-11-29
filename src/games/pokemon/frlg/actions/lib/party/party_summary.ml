module P = Summary_paging

(* After LEFT back to the info page: its slide over, so the DOWN that follows
   is not dropped (the summary takes no DOWN while a page flips). *)
let flip_ms = 400
let unread_species = "?"

(* The moves page's known moves, then back on the info page. *)
let read_moves () =
  P.to_page Summary_moves.moves_page;
  let moves = Summary_moves.settled_known () in
  P.to_page P.info_page;
  ignore (Effects.submit [ Wire.Wait { wait_ms = flip_ms } ] : Wire.batch_done);
  moves

let read_pages ~log ~level_of ~moves_of slot =
  let species =
    Option.value (P.settled Party_species.read_shown) ~default:unread_species
  in
  let level =
    if level_of species then P.settled Member_level.read_shown else None
  in
  let moves = if moves_of species then read_moves () else None in
  let member : Room_policy.member = { slot; species; level; moves } in
  log
    (Printf.sprintf "Party: slot %d is %s." slot
       (Room_policy.member_to_string member));
  member

let read ~log ~level_of ~moves_of () =
  P.each_member ~label:"party summary" ~log
    (read_pages ~log ~level_of ~moves_of)

let read_all ~log () =
  read ~log ~level_of:(fun _ -> true) ~moves_of:(fun _ -> true) ()
