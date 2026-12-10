module M = Menu_input

(* From A to the question's box; none means no boulder. *)
let box_ms = 3000

(* From the question's close to the message's box: the field effect. *)
let effect_ms = 5000

let shows ~timeout_ms reader =
  match Effects.await ~timeout_ms reader with
  | Holds _ -> true
  | Timeout -> false

(* A box as the settle reads one: the text box, or a selection box. *)
let box_up m = (Frlg_readers.Screen_facts.of_measurements m).dialog
let closed m = not (box_up m)

(* [button] pressed, a tap's release apart, until the first frame with no
   box. *)
let press_closed button what =
  M.press_until ~code:"boulder_push" what button ~cooldown_ms:M.tap_release_ms
    closed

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
  press_closed Wire.A "the overworld after Strength's question";
  if shows ~timeout_ms:effect_ms box_up then (
    log "Boulder: Strength's message; B until it closes.";
    press_closed Wire.B "the overworld after Strength's message")
  else log "Boulder: no message after the box: Strength was already on."

let use ~log direction =
  Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
      use_shown ~log direction)
