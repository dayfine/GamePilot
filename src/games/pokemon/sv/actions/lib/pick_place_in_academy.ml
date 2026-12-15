module List_reader = Sv_readers.Academy_place_list

let template : Sv_rules.Action.academy_place -> string = function
  | Schoolyard -> List_reader.schoolyard_template
  | Principal_office -> List_reader.principal_office_template

let templates : Sv_rules.Action.academy_place -> string list = function
  | Schoolyard ->
      [
        List_reader.schoolyard_template; List_reader.schoolyard_template_english;
      ]
  | Principal_office ->
      [
        List_reader.principal_office_template;
        List_reader.principal_office_template_english;
      ]

let shown_timeout_ms = 8_000
let confirm_gap_ms = 500

(* The wait after a Down for the highlight and its description to settle. A
   Down the game counts twice (12-14, at 300-600 ms apart) only moves the
   cursor further: the reads after it still find the place or run out. *)
let down_release_ms = 600

type game_steps = {
  wait_list_shown : timeout_ms:int -> bool;
  read_described : unit -> bool;
  press_down : unit -> unit;
  press_a : unit -> unit;
  wait : int -> unit;
}

(* Two reads apart, so a description still fading in or out is not taken. *)
let highlighted steps =
  steps.read_described ()
  &&
  (steps.wait confirm_gap_ms;
   steps.read_described ())

let rec down_to steps ~place ~max_presses ~downs =
  if highlighted steps then (
    steps.press_a ();
    Ok ())
  else if downs >= max_presses then
    Error
      (Printf.sprintf "%s is not highlighted on the place list after %d Downs."
         place downs)
  else (
    steps.press_down ();
    down_to steps ~place ~max_presses ~downs:(downs + 1))

let pick steps ~place ~max_presses =
  if steps.wait_list_shown ~timeout_ms:shown_timeout_ms then
    down_to steps ~place ~max_presses ~downs:0
  else
    Error
      (Printf.sprintf "the place list did not show within %d ms."
         shown_timeout_ms)

let fresh_frame_holds test =
  match Battle_press.read_frame () with Some m -> test m | None -> false

let wait_list_shown ~timeout_ms =
  Option.is_some
    (Battle_press.wait_until ~timeout_ms (fun () ->
         if fresh_frame_holds List_reader.shown then Some () else None))

let live_game_steps () =
  let submit = Battle_press.submit in
  let down : Story_input.press_timing =
    { Story_input.button with release = down_release_ms }
  in
  {
    wait_list_shown;
    read_described = (fun () -> fresh_frame_holds List_reader.described);
    press_down = (fun () -> Story_input.press_with down submit Wire.Down);
    press_a = (fun () -> Story_input.press submit Wire.A);
    wait = Battle_press.wait_ms;
  }

let run ~picture ~template_pngs ~place ~max_presses =
  let descriptions = List.map Effects.upload_template template_pngs in
  let place = Sv_rules.Action.academy_place_name place in
  Effects.with_probes (List_reader.probes_of ~picture ~descriptions) (fun () ->
      pick (live_game_steps ()) ~place ~max_presses)
  |> Result.map_error
       (Engine_run.Failure.cause ~repeats:false "pick_place_in_academy")
