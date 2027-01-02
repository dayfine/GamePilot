open Checkpoint_state
open Frlg_readers
module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

(* SlopeMechanics constants from PokemonFRLG_AutoStorySlope.h. *)
let roll_tile_ms = 100
let roll_tile_slowest_ms = 150
let brake_settle_ms = 300

(* Longer than the C++'s 40 ms so each tap steps a tile on Switch rather than
   turning in place, while staying below a two-tile bike step (~200 ms). *)
type step_ms = { tap : int; hold : int }

let step_ms = { tap = 100; hold = 320 }
let search_a_ms = 160
let search_wait_ms = 900
let close_presses = 4
let close_press_ms = 160
let close_wait_ms = 700
let battle_watch_ms = 2500
let max_roll_interrupts = 5

let parse_dir = function
  | "north" -> Some Grid_geometry.Direction.North
  | "south" -> Some South
  | "east" -> Some East
  | "west" -> Some West
  | _ -> None

let parse_pos_int s =
  match int_of_string_opt s with Some k when k > 0 -> Some k | _ -> None

type search_move = {
  dir : Grid_geometry.Direction.t;
  tiles : int;
  item : string;
}

type slope_move =
  | Step of Grid_geometry.Direction.t * int
  | Roll of int
  | Brake of int
  | Search of search_move

let parse_move s =
  let parsed =
    match
      String.split_on_char ' ' s |> List.filter (fun w -> String.length w > 0)
    with
    | [ "roll"; n ] -> Option.map (fun k -> Roll k) (parse_pos_int n)
    | [ "brake"; n ] -> Option.map (fun k -> Brake k) (parse_pos_int n)
    | [ "step"; d; n ] -> (
        match (parse_dir d, parse_pos_int n) with
        | Some dir, Some k -> Some (Step (dir, k))
        | _ -> None)
    | [ "search"; d; n; item ] -> (
        match (parse_dir d, parse_pos_int n) with
        | Some dir, Some tiles -> Some (Search { dir; tiles; item })
        | _ -> None)
    | _ -> None
  in
  Option.to_result ~none:("slope: unparsed move: " ^ s) parsed

let hold_b ms = Wire.press ~hold_ms:ms ~cooldown_ms:0 [ Wire.B ]
let hold_b_with btn ms = Wire.press ~hold_ms:ms ~cooldown_ms:0 [ Wire.B; btn ]

let step_cmds dir n =
  let pair =
    [ hold_b_with (Menu_input.dpad dir) step_ms.tap; hold_b step_ms.hold ]
  in
  hold_b step_ms.hold :: List.concat (List.init n (fun _ -> pair))

let close_item_cmds () =
  let pair = [ hold_b_with Wire.A close_press_ms; hold_b close_wait_ms ] in
  List.concat (List.init close_presses (fun _ -> pair))

let slope_probes = Screen_facts.probes @ Frlg_battle.Battle_look.probes

let battle_showing () =
  Option.fold ~none:false ~some:Battle_screen.battle_shows (Effects.read ())

let fight_battle t () =
  t.config.log "Slope: Biker battle started; fighting it.";
  let* () =
    Trainer_battles.play ~log:t.config.log
      ~fight:(Checkpoint_battles.battle t)
      ~battles:1 ()
  in
  Talk.scene ~log:t.config.log ()

let clear_unexpected_dialog t () =
  if battle_showing () then fight_battle t ()
  else
    match Effects.read () with
    | Some m when Dialog.dialog_up m -> (
        ignore (Effects.submit (close_item_cmds ()));
        match
          Effects.await ~timeout_ms:battle_watch_ms Battle_screen.battle_shows
        with
        | Effects.Holds _ -> fight_battle t ()
        | Effects.Timeout -> Ok ())
    | _ -> Ok ()

let search_one_tile dir =
  [
    hold_b_with (Menu_input.dpad dir) step_ms.tap;
    hold_b step_ms.hold;
    hold_b_with Wire.A search_a_ms;
    hold_b search_wait_ms;
  ]

let move_cmds = function
  | Step (dir, n) -> step_cmds dir n
  | Roll n ->
      [ Wire.Wait { wait_ms = (roll_tile_slowest_ms * n) + brake_settle_ms } ]
  | Brake n ->
      [ Wire.Wait { wait_ms = roll_tile_ms * n }; hold_b brake_settle_ms ]
  | Search { dir; tiles; _ } ->
      let tile = search_one_tile dir in
      hold_b step_ms.hold :: List.concat (List.init tiles (fun _ -> tile))

let split_chunks moves =
  let rec go acc = function
    | [] -> if acc = [] then [] else [ (List.rev acc, None) ]
    | Search s :: rest -> (List.rev acc, Some s) :: go [] rest
    | m :: rest -> go (m :: acc) rest
  in
  go [] moves

let slope_stop m = Dialog.dialog_up m || Battle_screen.battle_shows m

let close_if_dialog m =
  if (not (Battle_screen.battle_shows m)) && Dialog.dialog_up m then
    close_item_cmds ()
  else []

let finish_search_dialog t item =
  if battle_showing () then fight_battle t ()
  else (
    t.config.log
      (Printf.sprintf "Slope: dialog stopped search for %s (item unconfirmed)."
         item);
    Ok ())

let run_search_chunk t prefix (s : search_move) =
  t.config.log
    (Printf.sprintf "Slope: searching %d tiles for %s." s.tiles s.item);
  let cmds = List.concat_map move_cmds prefix @ move_cmds (Search s) in
  match Effects.race_then cmds ~stop:slope_stop ~then_:close_if_dialog with
  | Effects.Stopped m when Battle_screen.battle_shows m -> fight_battle t ()
  | Effects.Stopped _ -> finish_search_dialog t s.item
  | Effects.Finished _ ->
      Error
        (Failure.cause "slope_not_found" ("hidden item not found: " ^ s.item))

let rec run_roll t n left =
  match Effects.race (move_cmds (Roll n)) ~stop:slope_stop with
  | Effects.Finished _ -> Ok ()
  | Effects.Stopped _ ->
      let* () = clear_unexpected_dialog t () in
      if left <= 1 then Ok () else run_roll t n (left - 1)

let run_plain_move t = function
  | Roll n -> run_roll t n max_roll_interrupts
  | m ->
      ignore (Effects.submit (move_cmds m));
      clear_unexpected_dialog t ()

let run_chunk t (prefix, search) =
  match search with
  | None -> J.iter_list (run_plain_move t) prefix
  | Some s -> run_search_chunk t prefix s

let decode_moves args =
  let* raw = J.field ~where:"slope: " "moves" args in
  let* strs = J.strings "slope: moves" raw in
  if strs = [] then Error "slope: moves missing" else J.map_list parse_move strs

let slope t event args =
  match decode_moves args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok moves ->
      let run () = J.iter_list (run_chunk t) (split_chunks moves) in
      Effects.with_probes slope_probes run |> declared t event

let counted_items_init = 16

let check_found counted slug n =
  let prev = Option.value (Hashtbl.find_opt counted slug) ~default:0 in
  if n <= prev then
    Error
      (Failure.cause "item_not_found"
         (Printf.sprintf "%s: %d, was %d" slug n prev))
  else Ok ()

let read_bag_count ~log slug =
  match Menu_input.attempt (fun () -> Bag_items.count ~log slug) with
  | Error c -> Error c
  | Ok None ->
      Error (Failure.cause "count_unread" ("could not read count of " ^ slug))
  | Ok (Some n) -> Ok n

let count_one ~read_count counted ~found slug =
  let* n = read_count slug in
  let* () = if found then check_found counted slug n else Ok () in
  Hashtbl.replace counted slug n;
  Ok ()

let decode_count_items args =
  let* raw = J.field ~where:"count_items: " "items" args in
  let* slugs = J.strings "count_items: items" raw in
  let* found = J.bool_or ~where:"count_items: " ~default:false "found" args in
  if slugs = [] then Error "count_items: items missing" else Ok (slugs, found)

let count_items counted t _event args =
  match decode_count_items args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok (slugs, found) ->
      let read_count = read_bag_count ~log:t.config.log in
      Effects.with_probes Menu_input.probes (fun () ->
          J.iter_list (count_one ~read_count counted ~found) slugs)

let flee_battle_wait_ms = 10_000

let await_and_flee t () =
  match
    Effects.await ~timeout_ms:flee_battle_wait_ms Battle_screen.battle_shows
  with
  | Effects.Holds _ -> t.config.flee ()
  | Effects.Timeout ->
      Error
        (Failure.cause "flee_no_battle"
           "battle screen did not show before fleeing")

let flee_battle t event _args =
  let log = t.config.log in
  log "Story: fleeing from wild encounter.";
  let* () =
    Effects.with_probes Frlg_battle.Battle_look.probes (await_and_flee t)
  in
  Talk.scene ~log () |> declared t event

let full_hp_threshold = 0.99
let check_hp_floor = 0.95

let heal_to_full t _event _args =
  let log = t.config.log in
  let steps = Party_heal.live_game_steps ~log in
  let cfg_super : Party_heal.config =
    {
      slots = Some [ 1 ];
      status_item = "full-heal";
      hp_item = Some "super-potion";
      hp_threshold = full_hp_threshold;
      revive_item = "revive";
    }
  in
  let cfg_pot = { cfg_super with hp_item = Some "potion" } in
  Menu_input.run (fun () ->
      ignore (Party_heal.run steps cfg_super : Party_heal.heal_action list);
      ignore (Party_heal.run steps cfg_pot : Party_heal.heal_action list))

let verify_lead_health ~log (m : Party_health.member_health) =
  match (m.hp_ratio, m.status) with
  | None, _ -> Error (Failure.cause "hp_unread" "could not read lead HP")
  | Some r, _ when r < check_hp_floor ->
      Error (Failure.cause "hp_not_full" "lead HP is not full")
  | Some _, None ->
      Error (Failure.cause "status_unread" "could not read lead status")
  | Some _, Some Party_health.Statused ->
      Error (Failure.cause "status_not_clear" "lead still has a status")
  | Some _, Some Party_health.Healthy ->
      log "Story: lead HP is full and healthy.";
      Ok ()

let check_full_hp t _event _args =
  let log = t.config.log in
  let steps = Party_heal.live_game_steps ~log in
  Effects.with_probes Menu_input.probes (fun () ->
      let* health = Menu_input.attempt steps.read_party_health in
      match health with
      | m :: _ -> verify_lead_health ~log m
      | [] ->
          Error (Failure.cause "health_unread" "could not read party health"))

let actions t =
  let counted = Hashtbl.create counted_items_init in
  [
    ("slope", slope t);
    ("count_items", count_items counted t);
    ("flee_battle", flee_battle t);
    ("heal_to_full", heal_to_full t);
    ("check_full_hp", check_full_hp t);
  ]

let party_moves_kept =
  [ "slope"; "count_items"; "flee_battle"; "heal_to_full"; "check_full_hp" ]
