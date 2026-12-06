(* The number keyboard (Number_keyboard) on images/keyboard: SwSh's uniform
   number pad on console B (dark theme, 2026-12-06), empty and with a 1 typed,
   and the light and dark full keyboards and the HOME captures, which show the
   same keys' area in one theme's grey and so read as the pad (never with OK
   lit); with their colors shifted as well (fixtures/keyboard.shifted.probes.jsonl).

   Headroom on the lit pad over the shifts (threshold; worst shift): OK red
   <= 60, 13 (grey10); green >= 200, 230 (bright90); blue >= 160, 186
   (bright90); stddev sum <= 30, 0; dark keys' share > 0.55, 0.886 (gplus12).
   On the light name keyboards the light keys' share is 0.868 unshifted, 0.719
   at worst (rplus12), but 0.094 brightened by 1.1, where the light grey clips
   to white, as for Code_keyboard.

   No light-theme number pad is captured. The last case puts the light name
   keyboard's key shares (the light theme's greys over the pad's keys' area) in
   place of the lit pad's, its OK key's teal unchanged: what a lit light pad
   reads if its teal is the dark theme's, which is assumed, not measured. *)

open Switch
module N = Number_keyboard

let case name input expectation : Table_test.case = { name; input; expectation }
let fixtures = Image_probe_fixtures.read_image_probes "keyboard.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "keyboard.shifted.probes.jsonl"

let text probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  match (N.shown m, N.ok_lit m) with
  | _, true -> "pad, OK lit"
  | true, false -> "pad, OK unlit"
  | false, false -> "no pad"

let probes_of name = List.assoc ("./" ^ name ^ ".png") fixtures
let read name () = text (probes_of name)

let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let light image = List.mem "light" (String.split_on_char '-' image)

let expected image =
  if String.starts_with ~prefix:"./bright110/" image && light image then
    "no pad"
  else text (List.assoc (unshifted image) fixtures)

let shifted_cases =
  List.map
    (fun (image, probes) ->
      case ("shifted: " ^ image) (fun () -> text probes) (expected image))
    shifted

let is_keys (id, _) = String.starts_with ~prefix:"number_keyboard.keys_" id

(* The lit pad with the light name keyboard's key shares. *)
let lit_with_light_keys () =
  let lit =
    List.filter (fun p -> not (is_keys p)) (probes_of "swsh-number-dark-lit")
  in
  text (List.filter is_keys (probes_of "de-name-light-cursor-on-1") @ lit)

let () =
  Table_test.run "number_keyboard"
    ([
       case "SwSh's uniform number pad, empty (dark)"
         (read "swsh-number-dark-empty")
         "pad, OK unlit";
       case "SwSh's uniform number pad, a 1 typed (dark)"
         (read "swsh-number-dark-lit")
         "pad, OK lit";
       case "PLZA's German name keyboard (light)"
         (read "de-name-light-cursor-on-1")
         "pad, OK unlit";
       case "PLZA's Japanese name keyboard (light)"
         (read "ja-name-light-cursor-on-1")
         "pad, OK unlit";
       case "PLZA's code keyboard (dark)"
         (read "plza-code-dark-cursor-on-1")
         "pad, OK unlit";
       case "HOME (dark)" (read "home-cursor-on-last-played") "pad, OK unlit";
       case "the user select" (read "user-select") "pad, OK unlit";
       case "the lit pad with the light theme's keys (assumed teal)"
         lit_with_light_keys "pad, OK lit";
     ]
    @ shifted_cases)
