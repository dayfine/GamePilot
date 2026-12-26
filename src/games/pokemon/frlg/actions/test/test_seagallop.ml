(* The ferry action: a trip from its args and the harbor stood in, where it
   lands, and a crossing on a scripted screen read through the FRLG readers
   from the sailor's list recorded at One Island's harbor. *)

open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let outcome = function
  | Ok () -> "ok"
  | Error cause -> "failed " ^ Pokemon_engine.Failure.cause_to_string cause

let args to_ =
  Result.get_ok (Json_field.as_object "args" (`Assoc [ ("to", `String to_) ]))

let rec chain (c : Seagallop.choice) =
  string_of_int c.row
  ^ Option.fold ~none:"" ~some:(fun n -> ">" ^ chain n) c.next

let rows (t : Seagallop.trip) = String.concat " or " (List.map chain t.choices)

let trip ~from to_ () =
  match Seagallop.trip_of_args ~from (args to_) with
  | Error cause -> "failed " ^ Pokemon_engine.Failure.cause_to_string cause
  | Ok t ->
      let at = Seagallop.arrival t in
      Printf.sprintf "row %s; lands %s %s" (rows t) at.at_map
        (Grid_geometry.Tile_pos.to_string at.at_tile)

(* Every place the Rainbow Pass sails to from a harbor, and its rows: [a>b]
   is row a, then row b on the list it opens. *)
let places =
  [ "VermilionCity" ]
  @ List.map
      (fun n -> n ^ "Island")
      [ "One"; "Two"; "Three"; "Four"; "Five"; "Six"; "Seven" ]

let harbor_rows from () =
  List.filter (fun p -> p ^ "_Harbor" <> from && p <> from) places
  |> List.map (fun to_ ->
         match Seagallop.trip_of_args ~from:(Some from) (args to_) with
         | Error cause ->
             to_ ^ " failed " ^ Pokemon_engine.Failure.cause_to_string cause
         | Ok t -> to_ ^ " " ^ rows t)
  |> String.concat ", "

(* The list shows after the talk's A ([pages] text pages first, each turned by
   an A, each shown as [page]); each DOWN moves its arrow a row; A on a row
   closes it into "All aboard", the black of the crossing and the harbor. *)
let crossing_screen ?(pages = 0) ?(page = S.Dialog_arrow) ?(lists = 1)
    ~list_shows () =
  let row = ref 0 in
  let picked = ref 0 in
  fun screen (p : S.press) ->
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match p.buttons with
    | [ Wire.A ] when p.index < pages -> show 300 page
    | [ Wire.A ] when p.index = pages ->
        if list_shows then show 300 (S.Seagallop_list 0)
        else show 300 S.Overworld
    | [ Wire.Down ] ->
        incr row;
        show 50 (S.Seagallop_list !row)
    | [ Wire.A ] when !picked < lists - 1 ->
        incr picked;
        row := 0;
        show 50 S.Dialog;
        show 300 (S.Seagallop_list 0)
    | [ Wire.A ] ->
        show 50 S.Dialog;
        show 600 S.Black;
        show 2000 S.Overworld
    | _ -> ()

let run_sail ?pages ?page ?lists ~list_shows trip =
  let screen =
    S.create ~react:(crossing_screen ?pages ?page ?lists ~list_shows ()) ()
  in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () -> Seagallop.sail ~log:ignore trip))
  in
  Printf.sprintf "%s; %s" (outcome result) (S.presses_text screen)

let sail ?pages ?page ~list_shows to_ () =
  run_sail ?pages ?page ~list_shows
    (Result.get_ok
       (Seagallop.trip_of_args ~from:(Some "OneIsland_Harbor") (args to_)))

(* Vermilion's sailor, who has pages before his list, played on One Island's
   list frames: its second row. *)
let vermilion_pages ?page pages () =
  let list = Frlg_readers.Script_menu.seagallop_islands in
  run_sail ?page ~pages ~list_shows:true
    {
      from = "VermilionCity";
      to_ = { name = "ThreeIsland"; harbor = "ThreeIsland_Harbor" };
      choices = [ { list; row = 1; next = None } ];
    }

(* A row that opens another list (page 0's OTHER), played on One Island's
   list frames: row 1 opens a list read from its top, row 0 there. *)
let chained () =
  let list = Frlg_readers.Script_menu.seagallop_islands in
  let next = Some { Seagallop.list; row = 0; next = None } in
  run_sail ~lists:2 ~list_shows:true
    {
      from = "FourIsland_Harbor";
      to_ = { name = "FiveIsland"; harbor = "FiveIsland_Harbor" };
      choices = [ { list; row = 1; next } ];
    }

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "seagallop"
    [
      case "One Island to Two: under VERMILION, or the top row"
        (trip ~from:(Some "OneIsland_Harbor") "TwoIsland")
        "row 1 or 1 or 0; lands TwoIsland_Harbor (8, 5)";
      case "One Island to Three: the second row"
        (trip ~from:(Some "OneIsland_Harbor") "ThreeIsland")
        "row 2 or 2 or 1; lands ThreeIsland_Harbor (8, 5)";
      case "Two Island to One: under VERMILION, or the top row"
        (trip ~from:(Some "TwoIsland_Harbor") "OneIsland")
        "row 1 or 1 or 0; lands OneIsland_Harbor (8, 5)";
      case
        "Vermilion to One Island: page 0's top, through a ticket's list, or \
         the Tri-Pass's"
        (trip ~from:(Some "VermilionCity") "OneIsland")
        "row 0 or 0>0 or 0>0 or 0>0 or 0; lands OneIsland_Harbor (8, 5)";
      case "Vermilion to Three Island: the third row"
        (trip ~from:(Some "VermilionCity") "ThreeIsland")
        "row 2 or 0>2 or 0>2 or 0>2 or 2; lands ThreeIsland_Harbor (8, 5)";
      case "Vermilion to Seven Island: OTHER, then page 1's third row"
        (trip ~from:(Some "VermilionCity") "SevenIsland")
        "row 4>2 or 0>4>2 or 0>4>2 or 0>4>2; lands SevenIsland_Harbor (8, 5)";
      case "Four Island to Six: OTHER, then page 1's second row"
        (trip ~from:(Some "FourIsland_Harbor") "SixIsland")
        "row 4>1; lands SixIsland_Harbor (8, 5)";
      case "Six Island to Four: page 1 starts at FOUR past Five Island"
        (trip ~from:(Some "SixIsland_Harbor") "FourIsland")
        "row 4>0; lands FourIsland_Harbor (8, 5)";
      case "Vermilion to Navel Rock: the second row of either ticket list"
        (trip ~from:(Some "VermilionCity") "NavelRock")
        "row 1 or 1; lands NavelRock_Harbor (8, 5)";
      case "Vermilion to Birth Island: the third row with both tickets"
        (trip ~from:(Some "VermilionCity") "BirthIsland")
        "row 2 or 1; lands BirthIsland_Harbor (8, 5)";
      case "One Island to Vermilion: the top of the Pass's page or of the list"
        (trip ~from:(Some "OneIsland_Harbor") "VermilionCity")
        "row 0 or 0; lands VermilionCity (23, 32)";
      case "Two Island to Four: the page's fourth row only"
        (trip ~from:(Some "TwoIsland_Harbor") "FourIsland")
        "row 3; lands FourIsland_Harbor (8, 5)";
      case "Navel Rock back to Vermilion: the top of its two rows"
        (trip ~from:(Some "NavelRock_Harbor") "VermilionCity")
        "row 0; lands VermilionCity (23, 32)";
      case "Birth Island back to Vermilion: the top of its two rows"
        (trip ~from:(Some "BirthIsland_Harbor") "VermilionCity")
        "row 0; lands VermilionCity (23, 32)";
      case "Navel Rock's sailor sails only to Vermilion"
        (trip ~from:(Some "NavelRock_Harbor") "BirthIsland")
        "failed bad_args: ferry: NavelRock_Harbor's list has no BirthIsland";
      case "no ferry to Navel Rock from a Sevii harbor"
        (trip ~from:(Some "OneIsland_Harbor") "NavelRock")
        "failed bad_args: ferry: OneIsland_Harbor's list has no NavelRock";
      case "no list of One Island's has One Island"
        (trip ~from:(Some "OneIsland_Harbor") "OneIsland")
        "failed bad_args: ferry: OneIsland_Harbor's list has no OneIsland";
      case "no Seagallop at Cinnabar"
        (trip ~from:(Some "CinnabarIsland") "OneIsland")
        "failed bad_args: ferry: no Seagallop list is read at CinnabarIsland";
      case "no list of Seven Island's has Seven Island"
        (trip ~from:(Some "SevenIsland_Harbor") "SevenIsland")
        "failed bad_args: ferry: SevenIsland_Harbor's list has no SevenIsland";
      case "from Vermilion: page 0 (ONE to FOUR), page 1 (FIVE to SEVEN)"
        (harbor_rows "VermilionCity")
        "OneIsland 0 or 0>0 or 0>0 or 0>0 or 0, TwoIsland 1 or 0>1 or 0>1 or \
         0>1 or 1, ThreeIsland 2 or 0>2 or 0>2 or 0>2 or 2, FourIsland 3 or \
         0>3 or 0>3 or 0>3, FiveIsland 4>0 or 0>4>0 or 0>4>0 or 0>4>0, \
         SixIsland 4>1 or 0>4>1 or 0>4>1 or 0>4>1, SevenIsland 4>2 or 0>4>2 or \
         0>4>2 or 0>4>2";
      case "from One Island: page 0 less ONE, then the list without the pass"
        (harbor_rows "OneIsland_Harbor")
        "VermilionCity 0 or 0, TwoIsland 1 or 1 or 0, ThreeIsland 2 or 2 or 1, \
         FourIsland 3, FiveIsland 4>0, SixIsland 4>1, SevenIsland 4>2";
      case "from Two Island"
        (harbor_rows "TwoIsland_Harbor")
        "VermilionCity 0 or 0, OneIsland 1 or 1 or 0, ThreeIsland 2 or 2 or 1, \
         FourIsland 3, FiveIsland 4>0, SixIsland 4>1, SevenIsland 4>2";
      case "from Three Island"
        (harbor_rows "ThreeIsland_Harbor")
        "VermilionCity 0, OneIsland 1, TwoIsland 2, FourIsland 3, FiveIsland \
         4>0, SixIsland 4>1, SevenIsland 4>2";
      case "from Four Island: FOUR left out, page 0 ends at THREE"
        (harbor_rows "FourIsland_Harbor")
        "VermilionCity 0, OneIsland 1, TwoIsland 2, ThreeIsland 3, FiveIsland \
         4>0, SixIsland 4>1, SevenIsland 4>2";
      case "from Five Island: page 1 from FOUR, less FIVE"
        (harbor_rows "FiveIsland_Harbor")
        "VermilionCity 0, OneIsland 1, TwoIsland 2, ThreeIsland 3, FourIsland \
         4>0, SixIsland 4>1, SevenIsland 4>2";
      case "from Six Island"
        (harbor_rows "SixIsland_Harbor")
        "VermilionCity 0, OneIsland 1, TwoIsland 2, ThreeIsland 3, FourIsland \
         4>0, FiveIsland 4>1, SevenIsland 4>2";
      case "from Seven Island"
        (harbor_rows "SevenIsland_Harbor")
        "VermilionCity 0, OneIsland 1, TwoIsland 2, ThreeIsland 3, FourIsland \
         4>0, FiveIsland 4>1, SixIsland 4>2";
      case "no harbor stood in"
        (trip ~from:None "TwoIsland")
        "failed bad_args: ferry: no harbor to sail from: the position is \
         unknown";
      case "to Three Island: one DOWN, A, the crossing settled"
        (sail ~list_shows:true "ThreeIsland")
        "ok; A, down, A, B x5";
      case "a page before the list: turned with A, then the list read"
        (vermilion_pages 1) "ok; A x2, down, A, B x5";
      case "a still page with no arrow (the MysticTicket's): turned with A"
        (vermilion_pages ~page:S.Dialog 2)
        "ok; A x3, down, A, B x5";
      case "an island's list no reader reads: no A on it, which would sail"
        (sail ~pages:1 ~page:S.Dialog ~list_shows:true "ThreeIsland")
        "failed no_seagallop_list: the sailor's list did not show; A";
      case "a row that opens another list: A, then that list's row, A" chained
        "ok; A, down, A x2, B x5";
      case "a list that never shows fails"
        (sail ~list_shows:false "TwoIsland")
        "failed no_seagallop_list: the sailor's list did not show; A";
    ]
