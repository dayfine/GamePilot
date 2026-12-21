open Frlg_readers
module M = Menu_input

let settled read =
  let rec go previous reads =
    let r = read () in
    if r <> None && r = previous then r
    else if reads >= Summary_moves.max_reads then None
    else (
      Switch.Switch_presses.wait Summary_moves.reread_ms;
      go r (reads + 1))
  in
  go None 1

let info_page = 1
let summary_timeout_ms = 5000

(* The menu goes as the summary starts fading in, which takes a while. *)
let summary_opening m =
  Option.is_some (Summary_screen.page m) || not (Party_actions.member_menu m)

let current_page () =
  Option.bind (Effects.read ()) (fun m -> Summary_screen.page m)

let to_page page =
  let button =
    match current_page () with
    | Some p when p > page -> Wire.Left
    | _ -> Wire.Right
  in
  M.press_until
    ~max_presses:(2 * Summary_moves.moves_page)
    ~code:"no_summary"
    (Printf.sprintf "summary page %d" page)
    button ~cooldown_ms:Summary_moves.page_turn_ms
    (Summary_moves.on_page page)

let member_switch_ms = 500

let next_member () =
  M.press ~cooldown_ms:member_switch_ms Wire.Down;
  ignore
    (M.await_screen ~code:"no_summary" "the next member's info page"
       (Summary_moves.on_page info_page))

(* The party opened, then the first member's summary on its info page; the
   number of members the party shows. *)
let open_first_summary () =
  let shown =
    M.await_screen ~code:"no_party" "the party" Party_menu.party_menu
  in
  Party_actions.on_member_menu 1 (fun () ->
      Party_actions.choose_member_row Member_menu.summary_row
        ~taken:summary_opening);
  ignore
    (M.await_screen ~timeout_ms:summary_timeout_ms ~code:"no_summary"
       "the summary"
       (Summary_moves.on_page info_page));
  Party_menu.members shown

(* The number of members; 0, the Start menu left open for the close, on a
   save with no Pokémon yet (its Start menu has no POKéMON row). *)
let open_party_summary () =
  if Party_actions.open_party_if_any () then open_first_summary () else 0

(* [read] on each member from [slot] on, the reads so far in [acc], newest
   first; the pass opened on slot [first]. *)
let rec visit ?(first = 1) ~stop read slot n acc =
  if slot > n then List.rev acc else visit_member ~first ~stop read slot n acc

and visit_member ~first ~stop read slot n acc =
  if slot > first then next_member ();
  let r = read slot in
  if stop r then List.rev (r :: acc)
  else visit ~first ~stop read (slot + 1) n (r :: acc)

let until_member ~label ~log ~stop read =
  Effects.with_probes Summary_screen.probes (fun () ->
      let members = visit ~stop read 1 (open_party_summary ()) [] in
      M.close_to_overworld ~label ~log;
      members)

(* The party opened; slot [first]'s summary on its info page. *)
let open_summary_of first =
  Party_actions.on_member_menu first (fun () ->
      Party_actions.choose_member_row Member_menu.summary_row
        ~taken:summary_opening);
  ignore
    (M.await_screen ~timeout_ms:summary_timeout_ms ~code:"no_summary"
       "the summary"
       (Summary_moves.on_page info_page))

(* Slots [known + 1] to [n], from the open party. *)
let read_later read ~known n =
  if n <= known then []
  else (
    open_summary_of (known + 1);
    visit ~first:(known + 1) ~stop:(fun _ -> false) read (known + 1) n [])

let after_known ~label ~log ~known read =
  Effects.with_probes Summary_screen.probes (fun () ->
      Party_actions.open_party ();
      let shown =
        M.await_screen ~code:"no_party" "the party" Party_menu.party_menu
      in
      let n = Party_menu.members shown in
      let reads = read_later read ~known n in
      M.close_to_overworld ~label ~log;
      (n, reads))

(* Every member from the open party, unless [unchanged] holds for its look. *)
let read_unless_unchanged ~unchanged l read shown =
  if unchanged l then None
  else Some (read_later read ~known:0 (Party_menu.members shown))

let unless_unchanged ~label ~log ~look ~unchanged read =
  Effects.with_probes Summary_screen.probes (fun () ->
      Party_actions.open_party ();
      let shown =
        M.await_screen ~code:"no_party" "the party" Party_menu.party_menu
      in
      let l = look () in
      let reads = read_unless_unchanged ~unchanged l read shown in
      M.close_to_overworld ~label ~log;
      (l, reads))

let each_member ~label ~log read =
  until_member ~label ~log ~stop:(fun _ -> false) read
