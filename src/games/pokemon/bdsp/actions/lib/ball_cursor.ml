module BC = Bdsp_readers.Ball_carousel

type direction = Left | Right

type game_steps = {
  read_ball : unit -> BC.view option;
  press : direction -> unit;
  log : string -> unit;
}

let max_presses = 24
let direction_text = function Left -> "Left" | Right -> "Right"
let view_text = function BC.Ball name -> name | BC.Unknown_ball -> "unknown"

let rec repeat steps dir n =
  if n > 0 then (
    steps.press dir;
    repeat steps dir (n - 1))

let no_carousel name =
  Error
    (Printf.sprintf
       "BDSP: the ball carousel did not show while looking for %s; nothing \
        thrown"
       name)

let not_found name presses =
  Error
    (Printf.sprintf
       "BDSP: no %s in the ball carousel after a full lap (%d presses); \
        nothing thrown"
       name presses)

(* One press at a time; [seen] the balls read since the guess. *)
let rec scan steps ~name ~dir ~seen presses =
  match steps.read_ball () with
  | None -> no_carousel name
  | Some (BC.Ball shown) when shown = name -> Ok ()
  | Some (BC.Ball shown) when List.mem shown seen -> not_found name presses
  | Some _ when presses >= max_presses -> not_found name presses
  | Some view ->
      let seen = match view with BC.Ball shown -> shown :: seen | _ -> seen in
      steps.press dir;
      scan steps ~name ~dir ~seen (presses + 1)

let select steps ~name ~guess =
  match steps.read_ball () with
  | None -> no_carousel name
  | Some (BC.Ball shown) when shown = name -> Ok ()
  | Some view ->
      let dir = if guess < 0 then Left else Right in
      steps.log
        (Printf.sprintf "BDSP: carousel on %s; %d %s toward %s" (view_text view)
           (abs guess) (direction_text dir) name);
      repeat steps dir (abs guess);
      scan steps ~name ~dir ~seen:[] 0

let carousel_timeout_ms = 3000
let carousel_settle_ms = 250
let read_tries = 4

let await_view names =
  match
    Effects.await ~timeout_ms:carousel_timeout_ms (fun m ->
        BC.read m names <> None)
  with
  | Effects.Holds m -> BC.read m names
  | Effects.Timeout -> None

(* Two reads [carousel_settle_ms] apart that agree. *)
let rec settled_view names tries =
  match await_view names with
  | None -> None
  | Some first -> (
      Switch.Switch_presses.wait carousel_settle_ms;
      match await_view names with
      | Some second when second = first -> Some second
      | Some _ when tries > 1 -> settled_view names (tries - 1)
      | Some _ | None -> None)

let live_game_steps ~press ~log names =
  { read_ball = (fun () -> settled_view names read_tries); press; log }

let no_template name =
  Error
    (Printf.sprintf
       "BDSP: no icon template for %s, so the ball carousel cannot be checked \
        for it; nothing thrown"
       name)

let templates pngs ~wanted =
  if List.mem_assoc wanted pngs then
    Ok (List.map (fun (name, png) -> (name, Effects.upload_template png)) pngs)
  else no_template wanted

let guess ~last_ball ~first ~switch name =
  match last_ball with
  | None -> first
  | Some prev when prev <> name -> switch
  | Some _ -> 0

let button = function Left -> Wire.Left | Right -> Wire.Right

(* The carousel's probes on the next frame, for a reader of the log. *)
let log_scores ~log names =
  match Effects.await ~timeout_ms:carousel_timeout_ms (fun _ -> true) with
  | Effects.Holds m -> log ("BDSP: ball carousel: " ^ BC.describe m names)
  | Effects.Timeout -> ()

(* [select] on the open carousel; on a miss, its probes logged. *)
let select_logged ~picture ~log ~icons ~nav ~name ~guess =
  let press dir = nav (button dir) 1 and names = List.map fst icons in
  let steps = live_game_steps ~press ~log names in
  Effects.with_probes (BC.probes ~picture ~icons) (fun () ->
      let result = select steps ~name ~guess in
      if Result.is_error result then log_scores ~log names;
      result)

let ( let* ) = Result.bind

let turn_to ~picture ~log ~icons ~tap ~settle_ms ~nav ~last_ball ~first ~switch
    name =
  let* icons = templates icons ~wanted:name in
  tap Wire.X;
  Switch.Switch_presses.wait settle_ms;
  let guess = guess ~last_ball ~first ~switch name in
  select_logged ~picture ~log ~icons ~nav ~name ~guess
