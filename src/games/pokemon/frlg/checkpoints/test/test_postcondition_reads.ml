(* Postcondition_reads on a scripted screen (Scripted_screen): the party's
   species read member by member off the summary, from the overworld and back
   to it, and a plan that promises nothing reads nothing. *)

module S = Frlg_overworld_fixtures.Scripted_screen
module Party = Frlg_overworld_fixtures.Scripted_party

let names = [ "BLASTOISE"; "RATTATA"; "ODDISH"; "PIDGEY"; "ABRA"; "PIDGEY" ]
let levels = [ 52; 20; 18; 21; 33; 12 ]

(* The party on its summaries (Scripted_party). [lost_b] B presses on the
   member's menu after the summary are dropped (the menu still drawing). *)
let party_screen ?lost_b () =
  Party.react ?lost_b (List.map2 (fun n l -> Party.member n l) names levels)

let party_promised : Pokemon_engine.Postconditions.t =
  {
    position = None;
    party = Some (Party_includes { members = [ "abra" ]; slots = [] });
    items = [];
    coins = None;
    caught = None;
    money = None;
    flags = [];
    knows = [];
    levels = [];
    marks = None;
  }

let observed_text (o : Pokemon_engine.Postcondition_check.observed) =
  match o.party with
  | None -> "party not read"
  | Some members ->
      String.concat ", " (List.map (Option.value ~default:"?") members)

let read_party ?lost_b () =
  let screen = S.create ~react:(party_screen ?lost_b ()) () in
  let observed =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.observe ~log:ignore party_promised)
  in
  Printf.sprintf "%s; ends on %s" (observed_text observed)
    (S.screen_name (S.screen_at screen screen.S.clock_ms))

let nothing_promised () =
  let screen = S.create ~react:(party_screen ()) () in
  let observed =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.observe ~log:ignore
          { party_promised with party = None })
  in
  Printf.sprintf "%s; %d presses" (observed_text observed)
    (List.length screen.S.presses)

(* START opens the menu on POKéMON; A on BAG (row 2) the Items pocket with
   [items] on its list; B from the bag through a black fade back to the menu,
   from the menu to the overworld. *)
let bag_screen items screen (p : S.press) =
  let show ?(after_ms = 200) s = S.show screen ~at_ms:(p.at_ms + after_ms) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.Start ], _ -> show (S.Start_menu 0)
  | [ Wire.A ], S.Start_menu 2 -> show (S.Bag_items items)
  | [ Wire.B ], S.Bag_items _ ->
      show S.Black;
      show ~after_ms:800 (S.Start_menu 2)
  | [ Wire.B ], S.Start_menu _ -> show S.Overworld
  | _ -> ()

let items_promised : Pokemon_engine.Postconditions.t =
  {
    party_promised with
    party = None;
    items =
      [
        { bag_item = "revive"; count = Engine_postcondition.Count.Exactly 2 };
        {
          bag_item = "escape-rope";
          count = Engine_postcondition.Count.Exactly 3;
        };
      ];
  }

let read_items items () =
  let screen = S.create ~react:(bag_screen items) () in
  let observed =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.observe ~log:ignore items_promised)
  in
  Printf.sprintf "%s; ends on %s"
    (String.concat ", "
       (List.map (fun (i, n) -> Printf.sprintf "%s %d" i n) observed.items))
    (S.screen_name (S.screen_at screen screen.S.clock_ms))

(* At the start, only what a change is promised on: the Escape Ropes gained,
   not the Revives' exact count. *)
let read_at_start items () =
  let screen = S.create ~react:(bag_screen items) () in
  let promised =
    {
      items_promised with
      items =
        [
          { bag_item = "revive"; count = Engine_postcondition.Count.Exactly 2 };
          {
            bag_item = "escape-rope";
            count = Engine_postcondition.Count.Gained 1;
          };
        ];
    }
  in
  let start =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.at_start ~log:ignore promised)
  in
  Printf.sprintf "%s; ends on %s"
    (String.concat ", "
       (List.map (fun (i, n) -> Printf.sprintf "%s %d" i n) start.start_items))
    (S.screen_name (S.screen_at screen screen.S.clock_ms))

let read_level min () =
  let screen = S.create ~react:(party_screen ()) () in
  let promised =
    { party_promised with party = None; levels = [ { species = "abra"; min } ] }
  in
  let observed =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.observe ~log:ignore promised)
  in
  Printf.sprintf "%s; ends on %s"
    (String.concat "; "
       (List.map Pokemon_engine.Postcondition_check.result_to_string
          (Pokemon_engine.Postcondition_check.check promised observed)))
    (S.screen_name (S.screen_at screen screen.S.clock_ms))

(* Two Parasect, the old one first: only the one in slot 6 knows Spore
   (catcher_prep 02-train-catchers on console B). *)
let parasect_party () =
  Party.react
    [
      Party.member ~moves:[ "SLASH"; "GROWTH" ] "PARASECT" 95;
      Party.member "BLASTOISE" 52;
      Party.member "RATTATA" 20;
      Party.member "ODDISH" 18;
      Party.member "ABRA" 33;
      Party.member ~moves:[ "SPORE"; "LEECH LIFE" ] "PARASECT" 27;
    ]

let read_second_parasect () =
  let screen = S.create ~react:(parasect_party ()) () in
  let promised =
    {
      party_promised with
      party = None;
      knows = [ { species = "parasect"; moves = [ "spore" ] } ];
      levels = [ { species = "parasect"; min = 27 } ];
    }
  in
  let observed =
    S.run screen (fun () ->
        Frlg_checkpoints.Postcondition_reads.observe ~log:ignore promised)
  in
  Printf.sprintf "%s; ends on %s"
    (String.concat "; "
       (List.map Pokemon_engine.Postcondition_check.result_to_string
          (Pokemon_engine.Postcondition_check.check promised observed)))
    (S.screen_name (S.screen_at screen screen.S.clock_ms))

let cases : Table_test.case list =
  [
    {
      name = "each item's count read on its row of the bag";
      input = read_items [ ("POTION", 4); ("REVIVE", 2); ("ESCAPE ROPE", 13) ];
      expectation = "revive 2, escape-rope 13; ends on overworld";
    };
    {
      name = "an item the list ends without counts 0, not unread";
      input = read_items [ ("ESCAPE ROPE", 3) ];
      expectation = "revive 0, escape-rope 3; ends on overworld";
    };
    {
      name = "at the start, only the items promised as gained";
      input = read_at_start [ ("REVIVE", 2); ("ESCAPE ROPE", 4) ];
      expectation = "escape-rope 4; ends on overworld";
    };
    {
      name = "the party's species, slot 1 first, back on the overworld";
      input = read_party;
      expectation =
        "blastoise, rattata, oddish, pidgey, abra, pidgey; ends on overworld";
    };
    {
      name = "a B the member's menu drops is pressed again";
      input = read_party ~lost_b:1;
      expectation =
        "blastoise, rattata, oddish, pidgey, abra, pidgey; ends on overworld";
    };
    {
      name = "a member's level: the party read for its slot, then its summary";
      input = read_level 33;
      expectation = "level abra: passed: Lv 33; ends on overworld";
    };
    {
      name = "a member below its level";
      input = read_level 34;
      expectation =
        "level abra: failed: expected at least Lv 34, read Lv 33; ends on \
         overworld";
    };
    {
      name = "two of a species: each member's moves read, the second keeps it";
      input = read_second_parasect;
      expectation =
        "knows parasect: passed: slash, growth / spore, leech-life; level \
         parasect: passed: Lv 95 / Lv 27; ends on overworld";
    };
    {
      name = "nothing promised, nothing read";
      input = nothing_promised;
      expectation = "party not read; 0 presses";
    };
  ]

let () = Table_test.run "postcondition_reads" cases
