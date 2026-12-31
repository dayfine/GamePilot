open Frlg_readers

type press_timing = {
  button_hold_ms : int;
  button_cooldown_ms : int;
  down_hold_ms : int;
  down_cooldown_ms : int;
}

type timing = {
  look_ms : int;
  still_ms : int;
  menu_timeout_ms : int;
  list_timeout_ms : int;
  stop_prompt_ms : int;
  list_left_ms : int;
  evolution_hold_ms : int;
  evolution_timeout_ms : int;
  stats_presses : int;
  leave_list_taps : int;
}

let timing =
  {
    look_ms = 250;
    still_ms = 1500;
    menu_timeout_ms = 3000;
    list_timeout_ms = 8000;
    stop_prompt_ms = 8000;
    list_left_ms = 1500;
    evolution_hold_ms = 12_000;
    evolution_timeout_ms = 30_000;
    stats_presses = 3;
    leave_list_taps = 3;
  }

let still_ms = timing.still_ms
let evolution_hold_ms = timing.evolution_hold_ms

type context = {
  screens : Level_up_screens.context;
  buttons : press_timing;
  arrow : Effects.measurements -> bool;
  still_text : Effects.measurements -> bool;
  next_timeout_ms : int;
  stray_menu : Effects.measurements -> bool;
  back_after : ((Effects.measurements -> bool) * float) option;
  is_switch_offer : unit -> bool;
}

let forget_list = Level_up_screens.forget_list

let press_button c button =
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:c.buttons.button_hold_ms
           ~cooldown_ms:c.buttons.button_cooldown_ms [ button ];
       ]
      : Wire.batch_done)

let press_a c = press_button c Wire.A

let taps_down c n =
  if n > 0 then
    let tap =
      Wire.press ~hold_ms:c.buttons.down_hold_ms
        ~cooldown_ms:c.buttons.down_cooldown_ms [ Wire.Down ]
    in
    ignore (Effects.submit (List.init n (fun _ -> tap)) : Wire.batch_done)

let shows ~timeout_ms pred =
  match Effects.await ~timeout_ms pred with
  | Effects.Holds _ -> true
  | Effects.Timeout -> false

let gone ~timeout_ms pred = shows ~timeout_ms (fun m -> not (pred m))
let since_or_now prev = Some (Option.value prev ~default:(Effects.now ()))

let elapsed_at_least ms = function
  | Some since -> Effects.now () -. since >= ms
  | None -> false

(* Page 1, page 2, then the stats window closes: A while it shows (at most one
   per page and one lost), then wait for it to clear so a late frame is not
   counted as another level. *)
let rec through_stats c presses =
  if presses > 0 && shows ~timeout_ms:timing.look_ms c.screens.stats then (
    press_a c;
    through_stats c (presses - 1))
  else ignore (gone ~timeout_ms:timing.still_ms c.screens.stats : bool)

type quiet = { quiet_since : float option; absent_since : float option }

let no_quiet = { quiet_since = None; absent_since = None }

let watched c m =
  Level_up_screens.classify c.screens m <> None || c.stray_menu m || c.arrow m

let look_of_screen : Level_up_screens.screen -> Pokemon_battle.Level_up.look =
  function
  | Forget_list -> Forget_list
  | Move_prompt -> Move_prompt
  | Stats -> Stats None
  | Back -> Back
  | Evolving -> Evolving None

let classify_look c screen =
  match look_of_screen screen with
  | Pokemon_battle.Level_up.Move_prompt when c.is_switch_offer () ->
      Pokemon_battle.Level_up.Back
  | Pokemon_battle.Level_up.Stats who ->
      through_stats c timing.stats_presses;
      Pokemon_battle.Level_up.Stats who
  | look -> look

let still_elapsed c since =
  if elapsed_at_least (float_of_int timing.still_ms) since then (
    press_a c;
    None)
  else since

let advance_still c m quiet_since =
  if c.still_text m then still_elapsed c (since_or_now quiet_since) else None

let rec next_look c ~started q =
  if Effects.now () -. started > float_of_int c.next_timeout_ms then
    Pokemon_battle.Level_up.Timed_out
  else
    match Effects.await ~timeout_ms:timing.look_ms (watched c) with
    | Holds m -> on_watched c m ~started
    | Timeout -> on_quiet c ~started q

and on_watched c m ~started =
  match Level_up_screens.classify c.screens m with
  | Some look -> classify_look c look
  | None when c.stray_menu m ->
      press_button c Wire.B;
      ignore (gone ~timeout_ms:timing.list_left_ms c.stray_menu : bool);
      next_look c ~started no_quiet
  | None ->
      press_a c;
      next_look c ~started no_quiet

and on_quiet c ~started q =
  match Effects.read () with
  | None -> next_look c ~started q
  | Some m -> step_quiet c m ~started q

and step_quiet c m ~started q =
  match c.back_after with
  | Some (is_absent, after_ms) when is_absent m ->
      let absent_since = since_or_now q.absent_since in
      if elapsed_at_least after_ms absent_since then
        Pokemon_battle.Level_up.Back
      else next_look c ~started { quiet_since = None; absent_since }
  | _ ->
      let quiet_since = advance_still c m q.quiet_since in
      next_look c ~started { quiet_since; absent_since = None }

let next c () = next_look c ~started:(Effects.now ()) no_quiet

let rec open_list_loop c ~deadline quiet_since =
  if Effects.now () > deadline then false
  else
    match
      Effects.await ~timeout_ms:timing.look_ms (fun m ->
          forget_list m || c.arrow m)
    with
    | Holds m when forget_list m -> true
    | Holds _ ->
        press_a c;
        open_list_loop c ~deadline None
    | Timeout -> open_list_quiet c ~deadline quiet_since

and open_list_quiet c ~deadline quiet_since =
  let quiet_since =
    match Effects.read () with
    | Some m -> advance_still c m quiet_since
    | None -> None
  in
  open_list_loop c ~deadline quiet_since

let open_list c () =
  press_a c;
  let deadline = Effects.now () +. float_of_int timing.list_timeout_ms in
  open_list_loop c ~deadline None

let forget c row =
  taps_down c row;
  if
    shows ~timeout_ms:timing.menu_timeout_ms (fun m ->
        Move_list_cursor.row m = Some row)
  then (
    press_a c;
    gone ~timeout_ms:timing.list_timeout_ms forget_list)
  else false

(* "Stop learning ...?" after a NO or a list left: its box clears, returns,
   and YES (A, where its cursor starts) stops. *)
let stop_learning c () =
  let q = Level_up_screens.question c.screens in
  ignore (gone ~timeout_ms:timing.menu_timeout_ms q : bool);
  if shows ~timeout_ms:timing.stop_prompt_ms q then (
    press_a c;
    gone ~timeout_ms:timing.menu_timeout_ms q)
  else false

(* B leaves the list; a dropped B is retried while the list still shows. *)
let rec leave_list_after c taps =
  press_button c Wire.B;
  if gone ~timeout_ms:timing.list_left_ms forget_list then stop_learning c ()
  else taps > 1 && leave_list_after c (taps - 1)

let leave_list c () = leave_list_after c timing.leave_list_taps

let decline c () =
  press_button c Wire.B;
  stop_learning c ()

let not_evolving m = not (Evolution_screen.evolution_shows m)

let scene_goes_on c m =
  Level_up_screens.question c.screens m || forget_list m || c.arrow m

let hold_b_cancel () =
  let cmd =
    Wire.press ~hold_ms:timing.evolution_hold_ms ~cooldown_ms:0 [ Wire.B ]
  in
  ignore (Effects.submit [ cmd ] : Wire.batch_done)

(* B held from the scene's first look cancels an evolution while the sprites
   cycle. *)
let evolution c ~cancel : Pokemon_battle.Level_up.scene =
  if cancel then hold_b_cancel ();
  match Effects.await ~timeout_ms:timing.evolution_timeout_ms not_evolving with
  | Holds m when scene_goes_on c m -> Continues
  | Holds _ | Timeout -> Ended

let empty_list () : Pokemon_battle.Level_up.forget_list =
  { offered = None; known = [] }

let never_on _ = false
let never () = false

let make ~screens ~press ~arrow ~still_text ~next_timeout_ms
    ?(stray_menu = never_on) ?back_after ?(is_switch_offer = never)
    ?(read_forget_list = empty_list) ?(log = ignore) () :
    Pokemon_battle.Level_up.game_steps =
  let c =
    {
      screens;
      buttons = press;
      arrow;
      still_text;
      next_timeout_ms;
      stray_menu;
      back_after;
      is_switch_offer;
    }
  in
  {
    next = next c;
    open_list = open_list c;
    read_list = read_forget_list;
    forget = forget c;
    leave_list = leave_list c;
    decline = decline c;
    evolution = evolution c;
    log;
  }
