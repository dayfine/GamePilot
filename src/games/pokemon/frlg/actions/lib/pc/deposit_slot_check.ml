module P = Living_dex_plan

type game_steps = {
  move : Move_pokemon.game_steps;
  read_grid : unit -> bool list option;
}

let action = "check_deposit_slot"
let grid_reads = 2
let ( let* ) = Result.bind

let fail ?repeats code detail =
  Error (Pokemon_engine.Failure.cause ?repeats code detail)

let slot_str (s : P.slot) = Printf.sprintf "Box %d slot %d" s.box (s.pos + 1)

let rec read_grid steps tries =
  match steps.read_grid () with
  | None when tries > 1 -> read_grid steps (tries - 1)
  | read -> read

let run ~log steps (slot : P.slot) =
  let* () = Party_to_box.open_at_box ~last_box:(ref None) steps.move slot.box in
  let grid = read_grid steps grid_reads in
  steps.move.close ();
  match Option.map (fun g -> List.nth_opt g slot.pos) grid with
  | Some (Some false) ->
      log (Printf.sprintf "PC: %s is empty." (slot_str slot));
      Ok ()
  | Some (Some true) ->
      fail ~repeats:true "deposit_slot_occupied"
        (slot_str slot
       ^ " holds a Pokémon: move it to another box, save, and run again")
  | Some None | None ->
      fail "deposit_slot_unread" (slot_str slot ^ " did not read")

let decode ~where args =
  let* to_ = Deposit_target.decode ~where ~members:1 args in
  match to_ with
  | Some (Slot slot) -> Ok slot
  | _ -> Json_field.error "%sto is not {\"box\", \"pos\"}." where

let screen_game_steps ~log =
  let box = Box_to_party.screen_game_steps ~log in
  { move = box.move; read_grid = box.read_grid }

let check ~log (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Action_args.decode ~action decode args) (fun slot ->
      Menu_input.run (fun () ->
          Menu_input.raise_error (run ~log (screen_game_steps ~log) slot)))

let handlers ~log = [ (action, check ~log) ]
