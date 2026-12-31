module Input = Sv_actions.Story_input

type screen = {
  overworld : bool;
  map : Sv_readers.Map_screen.t;
  place_menu : Sv_readers.Map_place_menu.t;
}

type game_steps = {
  read_screen : unit -> screen;
  snap_to_flypoint : unit -> (unit, Engine_run.Failure.cause) result;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

let fly_confirm_timing = { Input.hold = 160; release = 1200 }
let fly_overworld_wait_ms = 30_000

(* How long A's menu at the cursor is looked for, and how many As open it. *)
type place_menu_limits = { look_ms : int; presses : int }

let place_menu_limits = { look_ms = 2000; presses = 3 }

(* A menu at the cursor shows once the map's own frame has gone, which a white
   map (Kitakami's Crystal Pool) would otherwise pass for one. *)
let place_menu_open s =
  s.map = Not_shown && s.place_menu <> Sv_readers.Map_place_menu.No_menu

let no_place_menu_text =
  Printf.sprintf "no menu opened at the map's cursor after %d presses of A."
    place_menu_limits.presses

(* The fork's loop: A whenever the map shows, until a menu opens at the
   cursor. *)
let rec open_place_menu steps pressed =
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  let { look_ms; presses } = place_menu_limits in
  match wait_for steps ~timeout_ms:look_ms place_menu_open with
  | Some s -> Ok s.place_menu
  | None ->
      let map_shows = (steps.read_screen ()).map <> Not_shown in
      if map_shows && pressed + 1 < presses then
        open_place_menu steps (pressed + 1)
      else Error (steps.failed "fly_failed" no_place_menu_text)

let no_fly_here_text =
  "the map's menu at the cursor offers no \"Fly here\" (\"Set as destination\" \
   or \"Clear destination\" first): the cursor is not on a flypoint."

(* The fork's B that closes a menu with no "Fly here". *)
let close_place_menu = { Input.hold = 480; release = 800 }

let map_back steps =
  match
    wait_for steps ~timeout_ms:place_menu_limits.look_ms (fun s ->
        s.map <> Not_shown)
  with
  | Some _ -> Ok ()
  | None ->
      Error
        (steps.failed "fly_failed"
           "the map did not show again after B closed the menu at the cursor.")

let rec choose_fly_here steps ~snap_again =
  let* menu = open_place_menu steps 0 in
  match menu with
  | Sv_readers.Map_place_menu.Fly_menu ->
      Ok (steps.log "SV fly: the menu at the cursor offers Fly here.")
  | Destination_menu when snap_again ->
      steps.log "SV fly: the menu at the cursor offers no Fly here: B.";
      Input.press_with close_place_menu steps.submit Wire.B;
      let* () = map_back steps in
      let* () = steps.snap_to_flypoint () in
      choose_fly_here steps ~snap_again:false
  | Destination_menu | No_menu ->
      Error (steps.failed "fly_failed" no_fly_here_text)

(* A (1.2 s after), then up to 2 s for a menu at the cursor; while none opens
   and the map shows, A again, at most 3 presses. With [snap_again], a menu
   with no "Fly here" is closed with B (480 ms, 800 ms after, as the fork's fly
   to a Pokémon Center), the map awaited 2 s, the cursor snapped onto the
   nearest flypoint icon and the menu opened once more; the fork returns false
   instead. On "Fly here", A and A on "Fly to this spot?" (1.2 s apart), then
   30 s for the overworld; the fork waits 2 minutes. Each wait failing is
   [fly_failed]. *)
let fly steps ~snap_again =
  let* () = choose_fly_here steps ~snap_again in
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  Input.press_with fly_confirm_timing steps.submit Wire.A;
  match
    wait_for steps ~timeout_ms:fly_overworld_wait_ms (fun s -> s.overworld)
  with
  | Some _ -> Ok ()
  | None ->
      Error
        (steps.failed "fly_failed"
           "did not return to the overworld within 30 s of flying.")
