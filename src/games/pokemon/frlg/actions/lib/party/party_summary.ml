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

(* An egg's summary has its info page only (pokefirered
   pokemon_summary_screen.c: no skills or moves page for an egg): no level, no
   moves, and no RIGHT that would wait for a page that never shows. *)
let reads_more_pages wants species =
  species <> Party_species.egg && wants species

let read_pages ~log ~read_level ~read_moves slot =
  let species =
    Option.value (P.settled Party_species.read_shown) ~default:unread_species
  in
  let level =
    if reads_more_pages read_level species then
      P.settled Member_level.read_shown
    else None
  in
  let moves =
    if reads_more_pages read_moves species then moves_page_known () else None
  in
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

type menu_read =
  | Unchanged of Frlg_readers.Party_menu_text.t
  | Read of {
      look : Frlg_readers.Party_menu_text.t option;
      members : Room_policy.member list;
    }

let look_now () =
  Option.bind (Effects.read ()) Frlg_readers.Party_menu_text.read

(* The menu's look after Party_actions.party_settle_ms, once two reads
   Summary_moves.reread_ms apart are the same. *)
let settled_look () =
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = Party_actions.party_settle_ms } ]
      : Wire.batch_done);
  let rec go previous reads =
    let look = look_now () in
    match (previous, look) with
    | Some p, Some l when Frlg_readers.Party_menu_text.same p l -> Some l
    | _ when reads >= Summary_moves.max_reads -> None
    | _ ->
        Switch.Switch_presses.wait Summary_moves.reread_ms;
        go look (reads + 1)
  in
  go None 1

let same_as kept look =
  match (kept, look) with
  | Some k, Some l -> Frlg_readers.Party_menu_text.same k l
  | _ -> false

let read_unless_unchanged ~log ~kept () =
  let look () =
    Effects.with_probes Frlg_readers.Party_menu_text.probes settled_look
  in
  let all _ = true in
  match
    P.unless_unchanged ~label:"party summary" ~log ~look
      ~unchanged:(same_as kept)
      (read_pages ~log ~read_level:all ~read_moves:all)
  with
  | Some l, None -> Unchanged l
  | look, members -> Read { look; members = Option.value members ~default:[] }
