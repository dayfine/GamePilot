module Place = Octopath0_readers.Field_place

type game_steps = {
  field : Place.t Game_screen.game_steps;
  close_game : unit -> (unit, string) result;
  start_game : unit -> (unit, string) result;
}

let ( let* ) = Result.bind

let live_game_steps ~log ~picture ~tile =
  {
    field = Game_screen.live_game_steps ~log Place.read;
    close_game = (fun () -> Switch.Game_entry.close_game ~log ~picture tile);
    start_game =
      (fun () ->
        Switch.Game_entry.start_game ~log ~picture ~game_slot:0 ~user_slot:0
          tile);
  }

(* The title shows some 30 s after the launch and the ship some 10 s later. *)
let between_presses_ms = 1200
let most_presses = 100
let settle_ms = 1500

let rec press_to_ship steps ~presses =
  let at_sea (p : Place.t) = p.at_sea in
  match steps.field.await ~timeout_ms:between_presses_ms at_sea with
  | Some _ ->
      steps.field.wait settle_ms;
      Ok ()
  | None when presses = 0 -> Error "the ship did not show after the restart"
  | None ->
      steps.field.press Wire.A;
      press_to_ship steps ~presses:(presses - 1)

let run steps =
  let* () = steps.close_game () in
  let* () = steps.start_game () in
  press_to_ship steps ~presses:most_presses
