(* pc_withdraw in a box with the Savanna wallpaper (Box 4's default), whose
   yellow Pc_screen reads as DEPOSIT's box chooser. The frame is the one an
   mGBA run waited on until its time limit: WITHDRAW POKéMON, the hand on Box
   4's title, an empty box. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Pc_withdraw_steps

type screen = Frlg_readers.Pc_screen.screen =
  | Overworld
  | Text
  | Pc_list
  | Storage_menu
  | Party_panel
  | Box_grid
  | Mon_menu
  | Box_chooser
  | Yes_no
  | Other
[@@deriving show]

type press = Pc_deposit_steps.press =
  | A
  | B
  | Up
  | Down
  | Left
  | Right
  | Box_title
  | Box_left
  | Box_right
  | Wait
  | Done
  | Fail of string
[@@deriving show]

let frame : Effects.measurements =
  match
    Image_probe_fixtures.read_image_probes
      "../../readers/test/fixtures/withdraw_box.mgba.probes.jsonl"
  with
  | [ (_, probes) ] -> { seq = 0; t_ms = 0.; probes }
  | images ->
      assert_failure (Printf.sprintf "%d frames, not 1" (List.length images))

(* [f] with every read answered by the frame, and no line of text read. *)
let on_frame f =
  let answer (type a) (eff : a Effect.t) :
      ((a, 'r) Effect.Deep.continuation -> 'r) option =
    match eff with
    | Effects.Read -> Some (fun k -> Effect.Deep.continue k (Some frame))
    | Effects.Await _ -> Some (fun k -> Effect.Deep.continue k Effects.Timeout)
    | Effects.Upload_template _ -> Some (fun k -> Effect.Deep.continue k "")
    | Effects.Subscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Unsubscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | _ -> None
  in
  Effect.Deep.try_with f () { effc = answer }

let empty_box = on_frame Pc_box_look.look

let look ?species ?panel_empty ?holds_item ?cursor ?label screen : P.look =
  { view = { screen; cursor }; label; species; panel_empty; holds_item }

let to_box =
  [
    look Overworld;
    look Text;
    look Pc_list ~cursor:0 ~label:"BILL'S PC";
    look Text;
    look Storage_menu ~cursor:0 ~label:P.withdraw_row;
  ]

(* The presses for the looks after the box opens. *)
let presses looks =
  let _, out =
    List.fold_left
      (fun (t, out) l ->
        let t, p = P.next t l in
        (t, p :: out))
      (P.start_for_species "horsea", [])
      (to_box @ looks)
  in
  List.filteri (fun i _ -> i >= List.length to_box) (List.rev out)

let presses_equal = equal_to ~printer:[%show: press list]
let times n look = List.init n (fun _ -> look)

let horsea =
  look Box_chooser ~species:"horsea" ~panel_empty:false ~holds_item:false

let withdraw_menu = look Mon_menu ~cursor:0 ~label:"WITHDRAW"

let cases =
  [
    ( "the frame reads as the box chooser" >:: fun _ ->
      assert_that empty_box.view.screen
        (equal_to ~printer:show_screen Box_chooser) );
    ( "the frame's PKMN DATA is read: blank" >:: fun _ ->
      assert_that empty_box.panel_empty
        (equal_to ~printer:[%show: bool option] (Some true)) );
    ( "an empty Savanna box is walked, then left through its title" >:: fun _ ->
      assert_that
        (presses (times (P.box_slots + 4) empty_box)
        |> List.filteri (fun i _ -> i >= P.box_slots - 1))
        (presses_equal [ Box_title; Box_left; Down; Left; Left ]) );
    ( "a withdraw from a Savanna box: the emptied slot ends it" >:: fun _ ->
      assert_that
        (presses
           [ horsea; withdraw_menu; empty_box; look Overworld; look Overworld ])
        (presses_equal [ A; A; B; Wait; Done ]) );
  ]

let () = run_test_tt_main ("pc withdraw savanna" >::: cases)
