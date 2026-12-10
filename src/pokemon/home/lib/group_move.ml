module B = Box_view

let ( let* ) = Result.bind

type game_steps = {
  drop_single : B.slot -> (Home_message.settled, string) result;
  expect_moved :
    from:B.slot list -> into:B.slot list -> string -> (unit, string) result;
  dismiss_message : unit -> bool;
  cancel_hold : unit -> unit;
  log : string -> unit;
}

let unsaved = "; Pokémon HOME left open, unsaved"

let other : B.pane -> B.pane = function
  | Home_box -> Game_box
  | Game_box -> Home_box

let on pane slots =
  List.map (fun (s : B.slot) -> ({ s with pane } : B.slot)) slots

let slot_number (s : B.slot) = string_of_int ((s.row * B.columns) + s.col + 1)

let slots_text = function
  | [] -> "none"
  | slots -> String.concat ", " (List.map slot_number slots)

let stayed what =
  Printf.sprintf "HOME's refusal stayed after %d presses of A (%s)%s"
    Home_message.max_presses what unsaved

let put_back steps ~what ~back =
  let rec answer n =
    if n >= Home_message.max_presses then Error (stayed what)
    else if steps.dismiss_message () then Ok ()
    else answer (n + 1)
  in
  let* () = answer 0 in
  steps.cancel_hold ();
  back ()

let not_landed what src =
  Printf.sprintf "%s: slots %s did not land%s" what (slots_text src) unsaved

let not_back what src =
  Printf.sprintf "%s: slots %s, refused, did not go back to their slots%s" what
    (slots_text src) unsaved

(* Whether the group from [src] landed (false: refused and put back). *)
let carried steps ~what ~drop src =
  let from = match src with (s : B.slot) :: _ -> s.pane | [] -> Home_box in
  let dst = on (other from) src in
  let* settled = drop () in
  match settled with
  | Home_message.Settled ->
      let* () = steps.expect_moved ~from:src ~into:dst (not_landed what src) in
      Ok true
  | Refused_held ->
      let back () =
        steps.expect_moved ~from:dst ~into:src (not_back what src)
      in
      let* () = put_back steps ~what ~back in
      Ok false

let refused_single what s =
  Printf.sprintf
    "HOME refuses slot %s alone (%s): put back; it stays, as a marked Pokémon \
     does."
    (slots_text [ s ]) what

let singles steps ~what src =
  let one refused s =
    let* landed =
      carried steps ~what ~drop:(fun () -> steps.drop_single s) [ s ]
    in
    if landed then Ok refused
    else (
      steps.log (refused_single what s);
      Ok (s :: refused))
  in
  let* refused =
    List.fold_left (fun acc s -> Result.bind acc (fun r -> one r s)) (Ok []) src
  in
  Ok (List.rev refused)

let refused_group what src =
  Printf.sprintf
    "HOME refuses the group of slots %s (%s): put back; moving them one at a \
     time."
    (slots_text src) what

let move steps ~what ~drop src =
  let* landed = carried steps ~what ~drop src in
  if landed then Ok []
  else
    match src with
    | [ s ] ->
        steps.log (refused_single what s);
        Ok [ s ]
    | _ ->
        steps.log (refused_group what src);
        singles steps ~what src
