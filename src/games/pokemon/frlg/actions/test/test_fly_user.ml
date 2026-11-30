(* Fly's user: FLY's row on a member's menu from the moves it knows, and the
   first member that knows Fly. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

let row moves () =
  Option.fold ~none:"none" ~some:string_of_int (Fly_user.menu_row moves)

let user party () =
  match Fly_user.first party with
  | Some { slot; menu_row } -> Printf.sprintf "slot %d, row %d" slot menu_row
  | None -> "none"

let decode json () =
  match
    Fly_args.decode
      (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))
  with
  | Ok { user = None; town } -> town.name ^ ", the first member that knows Fly"
  | Ok { user = Some { slot; menu_row }; town } ->
      Printf.sprintf "%s, slot %d, row %d" town.name slot menu_row
  | Error e -> e

(* Fly_user_choice on fake game steps: what each step did, the log, and the
   member remembered after. [flies] says which slots' Flies pass; a read
   finds [found]. *)
let fake_game_steps ~found ~flies calls : Fly_user_choice.game_steps =
  let note s = calls := s :: !calls in
  {
    read_user =
      (fun () ->
        note "read";
        Option.to_result found
          ~none:
            (Pokemon_engine.Failure.cause ~repeats:true "no_fly_user" "none"));
    fly_with =
      (fun (u : Fly_user.user) ->
        note (Printf.sprintf "fly slot %d" u.slot);
        if List.mem u.slot flies then Ok ()
        else
          Error
            (Pokemon_engine.Failure.cause ~repeats:true "fly_unavailable"
               "party still open"));
    close_menus =
      (fun () ->
        note "close";
        Ok ());
  }

let choose ?remembered ?planned ?found ~flies () =
  let memory = Field_move_memory.create () in
  Option.iter
    (fun slot ->
      Field_move_memory.remember memory Fly_user.fly { slot; menu_row = 2 })
    remembered;
  let calls = ref [] in
  let outcome =
    Fly_user_choice.fly
      ~log:(fun l -> calls := l :: !calls)
      memory
      (fake_game_steps
         ~found:(Option.map (fun slot -> { Fly_user.slot; menu_row = 2 }) found)
         ~flies calls)
      ~planned:
        (Option.map (fun slot -> { Fly_user.slot; menu_row = 2 }) planned)
  in
  let kept =
    Option.fold ~none:"none"
      ~some:(fun (u : Fly_user.user) -> string_of_int u.slot)
      (Field_move_memory.find memory Fly_user.fly)
  in
  Printf.sprintf "%s; %s; remembered %s"
    (match outcome with Ok () -> "ok" | Error c -> c.code)
    (String.concat " / " (List.rev !calls))
    kept

let () =
  Table_test.run "fly_user_choice"
    [
      case "nothing remembered: read, fly, remember"
        (choose ~found:4 ~flies:[ 4 ])
        "ok; read / fly slot 4; remembered 4";
      case "remembered: no read"
        (choose ~remembered:4 ~found:4 ~flies:[ 4 ])
        "ok; Fly: slot 4 (remembered). / fly slot 4; remembered 4";
      case "a plan's slot: no read, nothing remembered"
        (choose ~planned:2 ~flies:[ 2 ])
        "ok; fly slot 2; remembered none";
      case "the remembered member does not fly: forget, close, read once"
        (choose ~remembered:3 ~found:4 ~flies:[ 4 ])
        "ok; Fly: slot 3 (remembered). / fly slot 3 / Field moves: forgot fly \
         slot 3 (slot 3 did not fly: fly_unavailable). / Fly: reading the \
         party again. / close / read / fly slot 4; remembered 4";
      case "the read member does not fly either: the failure, no more reads"
        (choose ~remembered:3 ~found:4 ~flies:[])
        "fly_unavailable; Fly: slot 3 (remembered). / fly slot 3 / Field \
         moves: forgot fly slot 3 (slot 3 did not fly: fly_unavailable). / \
         Fly: reading the party again. / close / read / fly slot 4; remembered \
         4";
      case "nobody knows Fly: nothing remembered" (choose ~flies:[])
        "no_fly_user; read; remembered none";
    ];
  Table_test.run "fly_user"
    [
      case "Fly the only field move: the row after SUMMARY"
        (row [ "fly"; "gust"; "quick-attack"; "sand-attack" ])
        "2";
      case "a field move before it in move order comes first"
        (row [ "cut"; "fly"; "gust" ])
        "3";
      case "the menu follows move order, not the field moves' order"
        (row [ "fly"; "cut" ])
        "2";
      case "Teleport and Sweet Scent are field moves too"
        (row [ "teleport"; "sweet-scent"; "fly" ])
        "4";
      case "no Fly" (row [ "surf"; "strength" ]) "none";
      case "the first member that knows Fly"
        (user
           [
             [ "surf"; "strength"; "blizzard"; "bite" ];
             [ "cut"; "absorb" ];
             [ "fly"; "gust" ];
             [ "fly" ];
           ])
        "slot 3, row 2";
      case "nobody knows Fly" (user [ [ "surf" ]; [ "cut" ] ]) "none";
      case "fly args: a town alone"
        (decode {|{"town": "Route10"}|})
        "Route10, the first member that knows Fly";
      case "fly args: a slot picks the user"
        (decode {|{"town": "Route10", "slot": 4}|})
        "Route10, slot 4, row 2";
      case "fly args: a species left on the event is refused"
        (decode {|{"town": "Route10", "species": "pidgey"}|})
        "fly: species: a Fly uses the first member that knows Fly; give a slot \
         to pick one.";
    ]
