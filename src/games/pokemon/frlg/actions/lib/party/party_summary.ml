module P = Summary_paging

(* After LEFT back to the info page: its slide over, so the DOWN that follows
   is not dropped (the summary takes no DOWN while a page flips). *)
let flip_ms = 400
let unread_species = "?"

(* The moves page's known moves, then back on the info page. *)
let moves_page_known () =
  P.to_page Summary_moves.moves_page;
  let moves = Summary_moves.settled_known () in
  P.to_page P.info_page;
  ignore (Effects.submit [ Wire.Wait { wait_ms = flip_ms } ] : Wire.batch_done);
  moves

let read_pages ~log ~read_level ~read_moves slot =
  let species =
    Option.value (P.settled Party_species.read_shown) ~default:unread_species
  in
  let level =
    if read_level species then P.settled Member_level.read_shown else None
  in
  let moves = if read_moves species then moves_page_known () else None in
  let member : Room_policy.member = { slot; species; level; moves } in
  log
    (Printf.sprintf "Party: slot %d is %s." slot
       (Room_policy.member_to_string member));
  member

let read ~log ~read_level ~read_moves () =
  P.each_member ~label:"party summary" ~log
    (read_pages ~log ~read_level ~read_moves)

let read_all ~log () =
  read ~log ~read_level:(fun _ -> true) ~read_moves:(fun _ -> true) ()

let read_slot ~log ~read_level ~read_moves ~slot () =
  Effects.with_probes Frlg_readers.Summary_screen.probes (fun () ->
      Summary_moves.open_summary slot;
      let member = read_pages ~log ~read_level ~read_moves slot in
      Menu_input.close_to_overworld ~label:"party summary" ~log;
      member)

let read_after ~log ~known () =
  P.after_known ~label:"party summary" ~log ~known
    (read_pages ~log ~read_level:(fun _ -> true) ~read_moves:(fun _ -> true))
