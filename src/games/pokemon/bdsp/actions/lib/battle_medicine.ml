module Bag = Bdsp_readers.Bag_pocket_reader

let confirm_target ~settle_ms ~timeout_ms press_confirm =
  match Effects.await ~timeout_ms Bag.medicine_target_shown with
  | Effects.Holds _ ->
      Switch.Switch_presses.wait settle_ms;
      press_confirm ();
      Ok ()
  | Effects.Timeout ->
      Error "timed out waiting for the BDSP medicine target prompt"

let use ~picture ~settle_ms ~timeout_ms press_confirm =
  Effects.with_probes (Bag.medicine_target_probes ~picture) (fun () ->
      press_confirm ();
      Switch.Switch_presses.wait settle_ms;
      press_confirm ();
      confirm_target ~settle_ms ~timeout_ms press_confirm)
