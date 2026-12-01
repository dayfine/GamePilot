(* Look_picker on a scripted picker of 4 columns by 2 rows: no highlight until
   the first tilt, which lands on [first]; each tilt after moves the highlight
   one look on the grid. One read per screen read; the clock moves with the
   waits and presses. Also Name_keyboard's wait for the keyboard. *)

open OUnit2
open Matchers
module Picker = Pokemon_new_game.Look_picker

type input = Waited of int | Pressed of string | Tilted of (float * float)
[@@deriving show]

type error = Picker.error = Not_shown | Not_reached of int [@@deriving show]

type picker = {
  shown : bool;
  first : int option;  (** where the first tilt lands; [None]: never lights *)
  mutable look : int option;
  mutable clock : float;
  mutable inputs : input list;
}

let columns = 4
let rows = 2

let moved look (x, y) =
  let c, r = Picker.cell ~columns look in
  let c = max 0 (min (columns - 1) (c + int_of_float x))
  and r = max 0 (min (rows - 1) (r - int_of_float y)) in
  (r * columns) + c + 1

let tilt k xy =
  k.inputs <- k.inputs @ [ Tilted xy ];
  k.look <- (match k.look with None -> k.first | Some l -> Some (moved l xy))

let input k = function
  | Wire.Wait { wait_ms } ->
      k.inputs <- k.inputs @ [ Waited wait_ms ];
      k.clock <- k.clock +. float_of_int wait_ms
  | Press { left_stick = Some s; hold_ms; cooldown_ms; _ } ->
      tilt k (s :> float * float);
      k.clock <- k.clock +. float_of_int (hold_ms + cooldown_ms)
  | Press { buttons; hold_ms; cooldown_ms; _ } ->
      k.inputs <-
        k.inputs
        @ [
            Pressed (String.concat "+" (List.map Wire.string_of_button buttons));
          ];
      k.clock <- k.clock +. float_of_int (hold_ms + cooldown_ms)

let steps k : picker Switch.Menu_input.game_steps =
  {
    read_screen = (fun () -> k);
    submit = List.iter (input k);
    now = (fun () -> k.clock);
  }

let reads : picker Picker.picker =
  { shown = (fun k -> k.shown); highlighted = (fun k -> k.look); columns }

let pick ?(shown = true) ~first look =
  let k = { shown; first; look = None; clock = 0.; inputs = [] } in
  let result = Picker.pick (steps k) ~log:ignore reads look in
  (result, List.filter (function Waited _ -> false | _ -> true) k.inputs)

let is_pick = equal_to ~printer:[%show: (unit, error) result * input list]

let test_first_tilt_lands_on_it _ =
  assert_that (pick ~first:(Some 3) 3)
    (is_pick (Ok (), [ Tilted (-1., 0.); Pressed "A" ]))

let test_column_first _ =
  assert_that (pick ~first:(Some 1) 7)
    (is_pick
       ( Ok (),
         [
           Tilted (-1., 0.);
           Tilted (1., 0.);
           Tilted (1., 0.);
           Tilted (0., -1.);
           Pressed "A";
         ] ))

let test_never_lights _ =
  assert_that (pick ~first:None 2)
    (is_pick (Error (Not_reached 2), List.init 7 (fun _ -> Tilted (-1., 0.))))

let test_not_shown _ =
  assert_that
    (pick ~shown:false ~first:(Some 1) 1)
    (is_pick (Error Not_shown, []))

let test_message _ =
  assert_that
    (Picker.message (Not_reached 4))
    (equal_to "the look picker's highlight was not read on look 4.")

type keyboard = { shown_after_ms : float; mutable now : float }

let test_keyboard_settles _ =
  let k = { shown_after_ms = 500.; now = 0. } in
  let steps : keyboard Switch.Menu_input.game_steps =
    {
      read_screen = (fun () -> k);
      submit =
        List.iter (function
          | Wire.Wait { wait_ms } -> k.now <- k.now +. float_of_int wait_ms
          | Press _ -> ());
      now = (fun () -> k.now);
    }
  in
  let reads : keyboard Pokemon_new_game.Name_keyboard.reads =
    {
      shown = (fun k -> k.now >= k.shown_after_ms);
      cursor = (fun _ -> None);
      text_pixels = (fun _ -> 0);
    }
  in
  assert_that
    (Pokemon_new_game.Name_keyboard.wait_until_shown steps reads)
    (equal_to ~printer:[%show: (unit, string) result] (Ok ()));
  (* Shown at 500 ms, then 1 s for it to slide in. *)
  assert_that k.now (equal_to ~printer:string_of_float 1500.)

let () =
  run_test_tt_main
    ("look_picker"
    >::: [
           "the first tilt lands on the look: A" >:: test_first_tilt_lands_on_it;
           "tilts column first, then row" >:: test_column_first;
           "a picker that never lights: 7 tilts left" >:: test_never_lights;
           "no picker: nothing pressed" >:: test_not_shown;
           "the error's text" >:: test_message;
           "the keyboard: shown, then 1 s" >:: test_keyboard_settles;
         ])
