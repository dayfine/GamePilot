module M = Menu_input

let box_ms = 3000
let effect_ms = 5000
let mash_ms = 10_000

let taps button =
  let tap =
    M.hold ~hold_ms:M.tap_hold_ms ~cooldown_ms:M.tap_release_ms button
  in
  List.init (mash_ms / (M.tap_hold_ms + M.tap_release_ms)) (fun _ -> tap)

let shows ~timeout_ms reader =
  match Effects.await ~timeout_ms reader with
  | Holds _ -> true
  | Timeout -> false

(* A box as the settle reads one: the text box, or a selection box. *)
let box_up m = (Frlg_readers.Screen_facts.of_measurements m).dialog
let closed m = not (box_up m)

(* [button] tapped until the first frame with no box. *)
let mash_closed button what =
  match Effects.race (taps button) ~stop:closed with
  | Stopped _ -> ()
  | Finished _ -> M.fail "boulder_push" (what ^ " did not close")

(* B, not A, closes the message: an A that lands just after it closed would
   start the boulder's script again ("STRENGTH made it possible to move
   boulders around."). *)
let use_shown ~log direction =
  M.press Wire.A;
  if not (shows ~timeout_ms:box_ms box_up) then
    M.fail "boulder_push"
      (Printf.sprintf "no boulder %s: A for Strength showed nothing."
         (Grid_geometry.Direction.name direction));
  log "Boulder: Strength's question; A until it closes.";
  mash_closed Wire.A "Strength's question";
  if shows ~timeout_ms:effect_ms box_up then (
    log "Boulder: Strength's message; B until it closes.";
    mash_closed Wire.B "Strength's message")
  else log "Boulder: no message after the box: Strength was already on."

let use ~log direction =
  Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
      use_shown ~log direction)
