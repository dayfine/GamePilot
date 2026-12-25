module M = Menu_input
module Failure = Pokemon_engine.Failure

(* The bag closed back to the overworld as {!Bag_items.count} closes it. *)
let held ~log ball =
  Menu_step.result (fun () ->
      Bag_items.open_pocket_top Frlg_readers.Bag_screen.Poke_balls;
      let held = Option.is_some (Bag_items.list_row ball) in
      M.close "the bag" Frlg_readers.Bag_screen.bag_open;
      M.await_fade_in ~code:"not_closed" "the overworld after the bag";
      M.settle_closed ~label:"ball held" ~log;
      held)

let require ~held ball =
  match held ball with
  | Ok true -> Ok ()
  | Ok false ->
      Error
        (Failure.cause ~repeats:true "no_ball"
           (Printf.sprintf "no %s in the Poké Balls pocket" ball))
  | Error _ as e -> e
