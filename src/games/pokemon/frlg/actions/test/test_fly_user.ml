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

(* Fly_user_choice on fake game steps: [read_user] stands in for the summary
   pages (it finds [found]), [fly_with] for the Fly (it passes for the slots
   in [flies], else fails as the party still open), [close_menus] for the B
   presses. Each case checks one fact of one choice. *)
type choice = {
  outcome : string;  (** ["ok"] or the failure's code *)
  steps : string list;  (** the fake steps called, in order *)
  lines : string list;  (** the lines logged *)
  remembered : string;  (** the slot remembered after, or ["none"] *)
}

let user_in slot = { Fly_user.slot; menu_row = 2 }

let fake_game_steps ~found ~flies steps : Fly_user_choice.game_steps =
  let note s = steps := s :: !steps in
  {
    read_user =
      (fun () ->
        note "read";
        Option.to_result (Option.map user_in found)
          ~none:
            (Pokemon_engine.Failure.cause ~repeats:true "no_fly_user" "none"));
    fly_with =
      (fun (u : Fly_user.user) ->
        note (Printf.sprintf "fly %d" u.slot);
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
  let memory = Fly_user_memory.create () in
  Option.iter
    (fun slot -> Fly_user_memory.remember memory (user_in slot))
    remembered;
  let steps = ref [] and lines = ref [] in
  let outcome =
    Fly_user_choice.fly
      ~log:(fun l -> lines := l :: !lines)
      memory
      (fake_game_steps ~found ~flies steps)
      ~planned:(Option.map user_in planned)
  in
  {
    outcome = (match outcome with Ok () -> "ok" | Error c -> c.code);
    steps = List.rev !steps;
    lines = List.rev !lines;
    remembered =
      Option.fold ~none:"none"
        ~some:(fun (u : Fly_user.user) -> string_of_int u.slot)
        (Fly_user_memory.find memory);
  }

let outcome c () = c.outcome
let steps c () = String.concat ", " c.steps

let reads c () =
  string_of_int (List.length (List.filter (( = ) "read") c.steps))

let remembered c () = c.remembered
let logged line c () = string_of_bool (List.mem line c.lines)

let () =
  let fresh = choose ~found:4 ~flies:[ 4 ] ()
  and known = choose ~remembered:4 ~found:4 ~flies:[ 4 ] ()
  and planned = choose ~planned:2 ~flies:[ 2 ] ()
  and moved = choose ~remembered:3 ~found:4 ~flies:[ 4 ] ()
  and grounded = choose ~remembered:3 ~found:4 ~flies:[] ()
  and nobody = choose ~flies:[] () in
  Table_test.run "fly_user_choice"
    [
      case "nothing remembered: the party read" (reads fresh) "1";
      case "nothing remembered: the member read flies" (steps fresh)
        "read, fly 4";
      case "nothing remembered: the member read is remembered"
        (remembered fresh) "4";
      case "remembered: no read" (reads known) "0";
      case "remembered: it flies" (outcome known) "ok";
      case "remembered: logged as such"
        (logged "Fly: slot 4 (remembered)." known)
        "true";
      case "a plan's slot: no read" (steps planned) "fly 2";
      case "a plan's slot: nothing remembered" (remembered planned) "none";
      case "the remembered member does not fly: menus closed, the party read"
        (steps moved) "fly 3, close, read, fly 4";
      case "the remembered member does not fly: the one read flies"
        (outcome moved) "ok";
      case "the remembered member does not fly: the one read is remembered"
        (remembered moved) "4";
      case "the remembered member does not fly: logged"
        (logged "Fly: forgot slot 3 (slot 3 did not fly: fly_unavailable)."
           moved)
        "true";
      case "the member read does not fly either: read once only"
        (reads grounded) "1";
      case "the member read does not fly either: its failure" (outcome grounded)
        "fly_unavailable";
      case "nobody knows Fly: the read's failure" (outcome nobody) "no_fly_user";
      case "nobody knows Fly: nothing remembered" (remembered nobody) "none";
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
