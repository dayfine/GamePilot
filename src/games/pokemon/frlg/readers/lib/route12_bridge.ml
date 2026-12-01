let planks =
  Color_count.probe ~id:"route12.planks"
    (Game_pixels.box { x = 114.; y = 89.; w = 12.; h = 10. })
    { low = { r = 175; g = 155; b = 85 }; high = { r = 255; g = 240; b = 160 } }

let grass =
  Color_count.probe ~id:"route12.grass"
    (Game_pixels.box { x = 103.; y = 93.; w = 8.; h = 7. })
    { low = { r = 65; g = 155; b = 112 }; high = { r = 160; g = 255; b = 205 } }

let water =
  Color_count.probe ~id:"route12.water"
    (Game_pixels.box { x = 180.; y = 90.; w = 13.; h = 10. })
    { low = { r = 28; g = 75; b = 175 }; high = { r = 127; g = 200; b = 255 } }

let surroundings = [ planks; grass; water ]
let probes = surroundings @ Dialog.probes
let share (p : Wire.probe_spec) m = Color_count.share m p.id

let measured m =
  List.for_all
    (fun (p : Wire.probe_spec) -> Option.is_some (Effects.probe m p.id))
    probes

(* The clear samples from both backends have at least 0.92 in each box.
   Snorlax leaves only 0.11 of the plank box in range in the Switch sample. *)
let min_share = 0.8

let mostly p m =
  Option.fold ~none:false ~some:(fun n -> n >= min_share) (share p m)

type verdict = Clear | Unconfirmed | Unread

(* The diagonal planks directly beneath the player show through once Snorlax
   leaves. The grass and water pin the bridge in the shot and rule out other
   screens, including a Start menu over the water. The scene's last dialog
   can still show with the planks exposed. *)
let classify m =
  if not (measured m) then Unread
  else if
    List.for_all (fun p -> mostly p m) surroundings && not (Dialog.dialog_up m)
  then Clear
  else Unconfirmed

let read_timeout_ms = 500

let read () =
  Effects.with_probes probes (fun () ->
      match Effects.await ~timeout_ms:read_timeout_ms measured with
      | Holds m -> classify m
      | Timeout -> Unread)
