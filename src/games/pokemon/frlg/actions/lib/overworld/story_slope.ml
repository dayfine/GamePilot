open Checkpoint_state
open Frlg_readers
module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

(* SlopeMechanics constants from PokemonFRLG_AutoStorySlope.h. *)
let roll_tile_ms = 100
let roll_tile_slowest_ms = 150
let brake_settle_ms = 300

(* Four frames. The first step in a new direction needs three (bike.c: one turns
   the player, the next ends the turn, the third moves), so the C++'s 40 ms
   sometimes only turned; a tile takes six or more, so a tap never moves two. *)
let step_tap_ms = 66
let step_hold_ms = 320
let search_a_ms = 160
let search_wait_ms = 900
let close_presses = 4
let close_press_ms = 160
let close_wait_ms = 700
let battle_watch_ms = 2500

let dpad_of : Grid_geometry.Direction.t -> Wire.button = function
  | North -> Up
  | South -> Down
  | East -> Right
  | West -> Left

let parse_dir = function
  | "north" -> Some Grid_geometry.Direction.North
  | "south" -> Some South
  | "east" -> Some East
  | "west" -> Some West
  | _ -> None

type slope_move =
  | Step of Grid_geometry.Direction.t * int
  | Roll of int
  | Brake of int
  | Search of Grid_geometry.Direction.t * int * string

let parse_move s =
  match
    String.split_on_char ' ' s |> List.filter (fun w -> String.length w > 0)
  with
  | [ "roll"; n ] -> Option.map (fun k -> Roll k) (int_of_string_opt n)
  | [ "brake"; n ] -> Option.map (fun k -> Brake k) (int_of_string_opt n)
  | [ "step"; d; n ] -> (
      match (parse_dir d, int_of_string_opt n) with
      | Some dir, Some k -> Some (Step (dir, k))
      | _ -> None)
  | [ "search"; d; n; item ] -> (
      match (parse_dir d, int_of_string_opt n) with
      | Some dir, Some k -> Some (Search (dir, k, item))
      | _ -> None)
  | _ -> None

let hold_b ms = Wire.press ~hold_ms:ms ~cooldown_ms:0 [ Wire.B ]
let hold_b_with btn ms = Wire.press ~hold_ms:ms ~cooldown_ms:0 [ Wire.B; btn ]

let step_cmds dir n =
  let pair = [ hold_b_with (dpad_of dir) step_tap_ms; hold_b step_hold_ms ] in
  hold_b step_hold_ms :: List.concat (List.init n (fun _ -> pair))

let close_item_cmds () =
  let pair = [ hold_b_with Wire.A close_press_ms; hold_b close_wait_ms ] in
  List.concat (List.init close_presses (fun _ -> pair))

let slope_probes = Screen_facts.probes @ Frlg_battle.Battle_look.probes

let fight_if_battle t () =
  match Effects.read () with
  | Some m when Battle_screen.battle_shows m ->
      t.config.log "Slope: Biker battle started; fighting it.";
      let* () =
        Trainer_battles.play ~log:t.config.log
          ~fight:(Checkpoint_battles.battle t)
          ~battles:1 ()
      in
      Talk.scene ~log:t.config.log ()
  | _ -> Ok ()

let clear_unexpected_dialog t () =
  match Effects.read () with
  | Some m when Dialog.dialog_up m ->
      ignore (Effects.submit (close_item_cmds ()));
      ignore
        (Effects.await ~timeout_ms:battle_watch_ms Battle_screen.battle_shows);
      fight_if_battle t ()
  | _ -> fight_if_battle t ()

let search_one_tile dir =
  [
    hold_b_with (dpad_of dir) step_tap_ms;
    hold_b step_hold_ms;
    hold_b_with Wire.A search_a_ms;
    hold_b search_wait_ms;
  ]

let move_cmds = function
  | Step (dir, n) -> step_cmds dir n
  | Roll n ->
      [ Wire.Wait { wait_ms = (roll_tile_slowest_ms * n) + brake_settle_ms } ]
  | Brake n ->
      [ Wire.Wait { wait_ms = roll_tile_ms * n }; hold_b brake_settle_ms ]
  | Search (dir, n, _) ->
      let tile = search_one_tile dir in
      hold_b step_hold_ms :: List.concat (List.init n (fun _ -> tile))

let split_chunks moves =
  let rec go acc = function
    | [] -> if acc = [] then [] else [ (List.rev acc, None) ]
    | (Search _ as s) :: rest -> (List.rev acc, Some s) :: go [] rest
    | m :: rest -> go (m :: acc) rest
  in
  go [] moves

let slope_stop m = Dialog.dialog_up m || Battle_screen.battle_shows m
let close_if_dialog m = if Dialog.dialog_up m then close_item_cmds () else []

let run_search_chunk t prefix n item s =
  t.config.log (Printf.sprintf "Slope: searching %d tiles for %s." n item);
  let cmds = List.concat_map move_cmds prefix @ move_cmds s in
  match Effects.race_then cmds ~stop:slope_stop ~then_:close_if_dialog with
  | Effects.Stopped m when Battle_screen.battle_shows m -> fight_if_battle t ()
  | Effects.Stopped _ ->
      t.config.log ("Slope: found " ^ item ^ ".");
      Ok ()
  | Effects.Finished _ ->
      Error (Failure.cause "slope_not_found" ("hidden item not found: " ^ item))

let run_chunk t prefix = function
  | None ->
      ignore (Effects.submit (List.concat_map move_cmds prefix));
      clear_unexpected_dialog t ()
  | Some (Search (_, n, item) as s) -> run_search_chunk t prefix n item s
  | Some _ -> Ok ()

let rec run_chunks t = function
  | [] -> Ok ()
  | (prefix, search) :: rest ->
      Result.bind (run_chunk t prefix search) (fun () -> run_chunks t rest)

let decode_moves args =
  match J.find "moves" args with
  | Some (`List xs) ->
      let strs =
        List.filter_map (function `String s -> Some s | _ -> None) xs
      in
      let moves = List.filter_map parse_move strs in
      if strs = [] then Error "slope: moves missing"
      else if List.length moves <> List.length strs then
        Error "slope: unparsed move"
      else Ok moves
  | _ -> Error "slope: moves missing"

let slope t event args =
  match decode_moves args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok moves ->
      Effects.with_probes slope_probes (fun () ->
          run_chunks t (split_chunks moves))
      |> declared t event

let counted_items_init = 16
let counted_items : (string, int) Hashtbl.t = Hashtbl.create counted_items_init

let check_found slug n =
  let prev = Option.value (Hashtbl.find_opt counted_items slug) ~default:0 in
  if n <= prev then
    Menu_input.fail "item_not_found"
      (Printf.sprintf "%s: %d, was %d" slug n prev)

let count_one ~log ~found slug =
  match Bag_items.count ~log slug with
  | None -> Menu_input.fail "count_unread" ("could not read count of " ^ slug)
  | Some n ->
      if found then check_found slug n;
      Hashtbl.replace counted_items slug n

let count_items t _event args =
  let log = t.config.log in
  let items =
    match J.find "items" args with
    | Some (`List xs) ->
        Some (List.filter_map (function `String s -> Some s | _ -> None) xs)
    | _ -> None
  in
  let found =
    match J.find "found" args with Some (`Bool b) -> b | _ -> false
  in
  match items with
  | None ->
      Error
        (Failure.cause ~repeats:true "bad_args" "count_items: items missing")
  | Some slugs ->
      Menu_input.run (fun () -> List.iter (count_one ~log ~found) slugs)

let flee_battle_wait_ms = 10_000

let await_and_flee t () =
  ignore
    (Effects.await ~timeout_ms:flee_battle_wait_ms Battle_screen.battle_shows);
  t.config.flee ()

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
      ignore (Party_heal.run steps cfg_super);
      ignore (Party_heal.run steps cfg_pot))

let verify_lead_health ~log (m : Party_health.member_health) =
  let hp_ok =
    match m.hp_ratio with Some r -> r >= check_hp_floor | None -> true
  in
  if not hp_ok then Menu_input.fail "hp_not_full" "lead HP is not full"
  else if m.status = Some Party_health.Statused then
    Menu_input.fail "status_not_clear" "lead still has a status"
  else log "Story: lead HP is full and healthy."

let check_full_hp t _event _args =
  let log = t.config.log in
  let steps = Party_heal.live_game_steps ~log in
  Menu_input.run (fun () ->
      match steps.read_party_health () with
      | m :: _ -> verify_lead_health ~log m
      | [] -> log "Story: could not read party health; continuing.")

let actions t =
  [
    ("slope", slope t);
    ("count_items", count_items t);
    ("flee_battle", flee_battle t);
    ("heal_to_full", heal_to_full t);
    ("check_full_hp", check_full_hp t);
  ]

let party_moves_kept =
  [ "slope"; "count_items"; "flee_battle"; "heal_to_full"; "check_full_hp" ]
