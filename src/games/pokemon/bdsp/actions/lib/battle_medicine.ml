module Bag = Bdsp_readers.Bag_pocket_reader

(* NOTE: "settled" is a fixed settle_ms after the first frame showing the
   prompt, not the prompt held over several frames.
   TODO(test): a console run that heals mid-battle, to check settle_ms is
   enough before the confirming A. *)
let confirm_target ~settle_ms ~timeout_ms press_confirm =
  match Effects.await ~timeout_ms Bag.medicine_target_shown with
  | Effects.Holds _ ->
      Switch.Switch_presses.wait settle_ms;
      press_confirm ();
      Ok ()
  | Effects.Timeout ->
      Error "timed out waiting for the BDSP medicine target prompt"

let ( let* ) = Result.bind

let use ~picture ~settle_ms ~timeout_ms ~check press_confirm =
  Effects.with_probes (Bag.medicine_target_probes ~picture) (fun () ->
      let* () = check () in
      press_confirm ();
      Switch.Switch_presses.wait settle_ms;
      let* () = check () in
      press_confirm ();
      confirm_target ~settle_ms ~timeout_ms press_confirm)

let use_named ~picture ~settle_ms ~timeout_ms ~icon steps ~name ~first
    press_confirm =
  let probes =
    Bdsp_readers.Medicine_list.probes ~picture ~icons:[ (name, icon) ]
  in
  Effects.with_probes probes (fun () ->
      let* () = Medicine_cursor.select steps ~name ~first in
      use ~picture ~settle_ms ~timeout_ms
        ~check:(fun () -> Medicine_cursor.check steps ~name)
        press_confirm)
