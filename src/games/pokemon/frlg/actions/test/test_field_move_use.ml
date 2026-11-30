(* A field move used from the first member's menu that lists it (the fork's
   PokemonFRLG_AutoStoryPartyRoster_Tests.cpp, its use_field_move cases), on
   a fake party, and a Fly action's args. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

(* Each member's menu: its field moves ([None] a name not read), or [None]
   for a menu not read. *)
type fake = {
  menus : string option list option list;
  mutable steps : string list;  (** the steps called, last first *)
  mutable open_menu : int;  (** the slot whose menu is open, 0 for none *)
}

let note f s = f.steps <- s :: f.steps

let fake_game_steps f : Field_move_use.game_steps =
  {
    open_party =
      (fun () ->
        note f "party";
        Some (List.length f.menus));
    open_member_menu =
      (fun slot ->
        note f (Printf.sprintf "menu %d" slot);
        f.open_menu <- slot;
        true);
    read_member_menu =
      (fun () ->
        Option.map
          (fun field_moves -> { Member_menu_moves.field_moves })
          (List.nth f.menus (f.open_menu - 1)));
    close_member_menu =
      (fun () ->
        note f "B";
        f.open_menu <- 0;
        true);
    close = (fun () -> note f "close");
  }

let fly = [ Some "fly" ]
let nothing = []

(* A use of Fly with [recorded] (a slot) first: the outcome, the steps and
   the record after. FLY is taken from the menu of the slot it is on, and of
   its row. *)
let use ?recorded menus =
  let f = { menus; steps = []; open_menu = 0 } in
  let users = Party_field_moves.create () in
  Option.iter
    (fun slot ->
      Party_field_moves.record users ~move:"fly" ~slot ~species:"pidgey")
    recorded;
  let used =
    Field_move_use.use ~log:ignore (fake_game_steps f) users ~move:"fly"
      ~species:"" ~from_menu:(fun row ->
        note f (Printf.sprintf "FLY on slot %d row %d" f.open_menu row))
  in
  let outcome =
    match used with
    | Used () -> "used"
    | No_member -> "no member"
    | Menu_unread -> "menu unread"
  in
  ( outcome,
    String.concat ", " (List.rev f.steps),
    Field_move_users.to_text (Party_field_moves.users users) )

let outcome (o, _, _) () = o
let steps (_, s, _) () = s
let record (_, _, r) () = r

let decode json () =
  match
    Fly_args.decode
      (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))
  with
  | Ok { user = None; town } -> town.name ^ ", the member whose menu lists FLY"
  | Ok { user = Some { slot; menu_row }; town } ->
      Printf.sprintf "%s, slot %d, row %d" town.name slot menu_row
  | Error e -> e

let first = use [ Some nothing; Some [ Some "cut" ]; Some fly ]
let recorded = use ~recorded:3 [ Some nothing; Some nothing; Some fly ]
let stale = use ~recorded:1 [ Some nothing; Some nothing; Some fly ]
let gone = use ~recorded:5 [ Some nothing; Some fly ]
let under = use [ Some [ Some "teleport"; Some "fly" ] ]
let nobody = use ~recorded:1 [ Some nothing; Some [ Some "cut" ] ]
let past_unread = use [ None; Some fly ]
let unread_name = use [ Some [ Some "cut"; None ]; Some fly ]
let unread_only = use ~recorded:1 [ None; Some [ Some "cut" ] ]

let () =
  Table_test.run "field_move_use"
    [
      case "first use: the menus down to the user's, no summary" (steps first)
        "party, menu 1, B, menu 2, B, menu 3, FLY on slot 3 row 1";
      case "first use: used" (outcome first) "used";
      case "first use: the user recorded" (record first) "fly=3:";
      case "recorded: its menu only" (steps recorded)
        "party, menu 3, FLY on slot 3 row 1";
      case "a stale record: B, then the scan from the lead, slot 1 once"
        (steps stale) "party, menu 1, B, menu 2, B, menu 3, FLY on slot 3 row 1";
      case "a stale record: replaced" (record stale) "fly=3:";
      case "a record past the party's members: the scan only" (steps gone)
        "party, menu 1, B, menu 2, FLY on slot 2 row 1";
      case "FLY under another field move: its own row" (steps under)
        "party, menu 1, FLY on slot 1 row 2";
      case "no member lists FLY: every menu once, the party closed"
        (steps nobody) "party, menu 1, B, menu 2, B, close";
      case "no member lists FLY" (outcome nobody) "no member";
      case "no member lists FLY: the record forgotten" (record nobody) "";
      case "a menu not read: passed, a later member flies" (steps past_unread)
        "party, menu 1, B, menu 2, FLY on slot 2 row 1";
      case "a field move's name not read: passed" (outcome unread_name) "used";
      case "none read lists FLY, one not read: unread" (outcome unread_only)
        "menu unread";
      case "none read lists FLY, one not read: the record kept"
        (record unread_only) "fly=1:pidgey";
      case "fly args: a town alone"
        (decode {|{"town": "Route10"}|})
        "Route10, the member whose menu lists FLY";
      case "fly args: a slot picks the user"
        (decode {|{"town": "Route10", "slot": 4}|})
        "Route10, slot 4, row 2";
      case "fly args: a species left on the event is refused"
        (decode {|{"town": "Route10", "species": "pidgey"}|})
        "fly: species: a Fly uses the first member whose menu lists FLY; give \
         a slot to pick one.";
    ]
