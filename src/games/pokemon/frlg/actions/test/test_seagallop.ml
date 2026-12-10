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

let trip ~from to_ () =
  match Seagallop.trip_of_args ~from (args to_) with
  | Error cause -> "failed " ^ Pokemon_engine.Failure.cause_to_string cause
  | Ok t ->
      let at = Seagallop.arrival t in
      let rows =
        List.map (fun (c : Seagallop.choice) -> string_of_int c.row) t.choices
      in
      Printf.sprintf "row %s; lands %s %s"
        (String.concat " or " rows)
        at.at_map
        (Grid_geometry.Tile_pos.to_string at.at_tile)

(* The list shows after the talk's A ([pages] text pages first, each turned by
   an A, each shown as [page]); each DOWN moves its arrow a row; A on a row
   closes it into "All aboard", the black of the crossing and the harbor. *)
let crossing_screen ?(pages = 0) ?(page = S.Dialog_arrow) ~list_shows () =
  let row = ref 0 in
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
    | [ Wire.A ] ->
        show 50 S.Dialog;
        show 600 S.Black;
        show 2000 S.Overworld
    | _ -> ()

let sail ?pages ?page ~list_shows to_ () =
  let screen =
    S.create ~react:(crossing_screen ?pages ?page ~list_shows ()) ()
  in
  let trip =
    Result.get_ok
      (Seagallop.trip_of_args ~from:(Some "OneIsland_Harbor") (args to_))
  in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () -> Seagallop.sail ~log:ignore trip))
  in
  Printf.sprintf "%s; %s" (outcome result) (S.presses_text screen)

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "seagallop"
    [
      case "One Island to Two: the top row"
        (trip ~from:(Some "OneIsland_Harbor") "TwoIsland")
        "row 1 or 0; lands TwoIsland_Harbor (8, 5)";
      case "One Island to Three: the second row"
        (trip ~from:(Some "OneIsland_Harbor") "ThreeIsland")
        "row 2 or 1; lands ThreeIsland_Harbor (8, 5)";
      case "Two Island to One: the top row"
        (trip ~from:(Some "TwoIsland_Harbor") "OneIsland")
        "row 1 or 0; lands OneIsland_Harbor (8, 5)";
      case "Vermilion to One Island: the top row of four"
        (trip ~from:(Some "VermilionCity") "OneIsland")
        "row 0; lands OneIsland_Harbor (8, 5)";
      case "Vermilion to Three Island: the third row"
        (trip ~from:(Some "VermilionCity") "ThreeIsland")
        "row 2; lands ThreeIsland_Harbor (8, 5)";
      case "Vermilion to Navel Rock: the second row of either ticket list"
        (trip ~from:(Some "VermilionCity") "NavelRock")
        "row 1 or 1; lands NavelRock_Harbor (8, 5)";
      case "Vermilion to Birth Island: the third row with both tickets"
        (trip ~from:(Some "VermilionCity") "BirthIsland")
        "row 2 or 1; lands BirthIsland_Harbor (8, 5)";
      case "One Island to Vermilion: the top of the Rainbow Pass's page"
        (trip ~from:(Some "OneIsland_Harbor") "VermilionCity")
        "row 0; lands VermilionCity (23, 32)";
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
      case "Three Island's list is not read"
        (trip ~from:(Some "ThreeIsland_Harbor") "OneIsland")
        "failed bad_args: ferry: no Seagallop list is read at \
         ThreeIsland_Harbor";
      case "no harbor stood in"
        (trip ~from:None "TwoIsland")
        "failed bad_args: ferry: no harbor to sail from: the position is \
         unknown";
      case "to Three Island: one DOWN, A, the crossing settled"
        (sail ~list_shows:true "ThreeIsland")
        "ok; A, down, A, B x5";
      case "a page before the list: turned with A, then the list read"
        (sail ~pages:1 ~list_shows:true "ThreeIsland")
        "ok; A x2, down, A, B x5";
      case "a still page with no arrow (the MysticTicket's): turned with A"
        (sail ~pages:2 ~page:S.Dialog ~list_shows:true "ThreeIsland")
        "ok; A x3, down, A, B x5";
      case "a list that never shows fails"
        (sail ~list_shows:false "TwoIsland")
        "failed no_seagallop_list: the sailor's list did not show; A";
    ]
