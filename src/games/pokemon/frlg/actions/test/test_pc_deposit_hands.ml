(* Pc_deposit_steps on a fake party panel with a white icon: Lugia's lights
   the hand area of the slot below its own (the hand is drawn over the box
   above its slot), whiter than the hand, so the fork's whitest-area cursor
   reads that slot wherever the hand is. Console B, 2026-12-10
   (make-room testing 1-3): Ho-Oh then Lugia, Lugia alone in a party of 5,
   and of 6; each looped "party panel (cursor 5): UP" until the presses ran
   out. The lit areas are those measured on the run's frames (the reader
   test's pc-deposit-lugia-20261210 set). *)

open Frlg_actions
module S = Frlg_readers.Pc_screen
module P = Pc_deposit_steps

let positions = 7

type pc = {
  mutable party : string list;
  mutable hand : int;
  mutable screen : S.screen;
}

let white_icon = "lugia"

(* The areas lit: the hand's, and the one under each right-column white icon
   (slots 1-5; the lead's box sits apart). *)
let hands pc =
  let icons =
    List.concat
      (List.mapi
         (fun i s -> if i >= 1 && s = white_icon then [ i + 1 ] else [])
         pc.party)
  in
  List.sort_uniq compare (pc.hand :: icons)

(* The fork's cursor: the whitest area, an icon's over the hand alone. *)
let fork_cursor pc =
  match List.filter (fun h -> h <> pc.hand) (hands pc) with
  | [] -> pc.hand
  | icons -> List.fold_left max 0 icons

(* [fork_only]: the lit areas as the fork sees them, its cursor alone. *)
let look ~fork_only pc : P.look =
  let panel = pc.screen = Party_panel in
  let label = if pc.screen = Mon_menu then Some P.store_row else None in
  {
    view =
      {
        screen = pc.screen;
        cursor =
          (match pc.screen with
          | Party_panel -> Some (fork_cursor pc)
          | Mon_menu -> Some 0
          | _ -> None);
      };
    label;
    species = (if panel then List.nth_opt pc.party pc.hand else None);
    box_full = false;
    remove_mail = false;
    hands =
      (if not panel then []
       else if fork_only then [ fork_cursor pc ]
       else hands pc);
  }

let store pc =
  pc.party <- List.filteri (fun i _ -> i <> pc.hand) pc.party;
  pc.screen <- Party_panel

let press pc (p : P.press) =
  match (pc.screen, p) with
  | Party_panel, Up -> pc.hand <- (pc.hand + positions - 1) mod positions
  | Party_panel, Down -> pc.hand <- (pc.hand + 1) mod positions
  | Party_panel, A when pc.hand < List.length pc.party -> pc.screen <- Mon_menu
  | Mon_menu, A -> pc.screen <- Box_chooser
  | Box_chooser, A -> store pc
  | _ -> ()

(* From the party panel, the hand on the lead: the stored species and the
   party left once the steps press B there, or why they stopped. *)
let deposit ?(fork_only = false) party targets () =
  let pc = { party; hand = 0; screen = Party_panel } in
  let rec go t n =
    if n = 0 then "out of presses"
    else
      match P.next t (look ~fork_only pc) with
      | _, P.Fail why -> "fail: " ^ why
      | t, B when pc.screen = Party_panel ->
          Printf.sprintf "stored %s; left %s"
            (String.concat " " (P.deposited t))
            (String.concat " " pc.party)
      | t, p ->
          press pc p;
          go t (n - 1)
  in
  go (P.start targets) 80

let case name input expectation : Table_test.case = { name; input; expectation }
let five = [ "parasect"; "scyther"; "pidgeotto"; "blastoise" ]

let () =
  Table_test.run "pc deposit hands"
    [
      case "testing 1: Ho-Oh then Lugia, Lugia moved up to slot 5"
        (deposit (five @ [ "ho-oh"; white_icon ]) [ "ho-oh"; "lugia" ])
        "stored ho-oh lugia; left parasect scyther pidgeotto blastoise";
      case "testing 2: Lugia alone in a party of 5"
        (deposit (five @ [ white_icon ]) [ "lugia" ])
        "stored lugia; left parasect scyther pidgeotto blastoise";
      case "testing 3: Lugia in a party of 6"
        (deposit (five @ [ white_icon; "oddish" ]) [ "lugia" ])
        "stored lugia; left parasect scyther pidgeotto blastoise oddish";
      case "two Lugias, two white icons"
        (deposit (five @ [ white_icon; white_icon ]) [ "lugia"; "lugia" ])
        "stored lugia lugia; left parasect scyther pidgeotto blastoise";
      case "testing 2 with the fork's cursor alone: the loop seen on console B"
        (deposit ~fork_only:true (five @ [ white_icon ]) [ "lugia" ])
        "out of presses";
    ]
