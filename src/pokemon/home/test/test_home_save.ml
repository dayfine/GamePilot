(* Home_bank.save on a scripted HOME whose screens are the reader captures
   (fixtures/home.probes.jsonl): + and A, then HOME's "?" warning until an A,
   then the saving banner for 20 s, its frames alternating with the spinner
   that console A's run 2026-12-05-01-dex-sync-testing-7 took for the warning
   three times, then the saved banner (its first characters for 150 ms, then
   its line under the arrow) until an A, then the main menu. One frame per ms.
   And the same save replayed on console A's frames of 2026-12-10-01-dex-sync-
   testing-7, whose saving banner typed its first line alone. *)

open OUnit2
open Matchers

let fixtures = Image_probe_fixtures.read_image_probes "home.probes.jsonl"
let capture name = List.assoc ("./" ^ name ^ ".png") fixtures

type screen =
  | Boxes
  | Asked
  | Warning
  | Saving of int
  | Saved of int
  | Main_menu

let saved_typing_ms = 150

type t = {
  mutable clock_ms : int;
  mutable screen : screen;
  mutable presses : Wire.button list;
  mutable logs : string list;
  saving_ms : int;
}

let probes t =
  match t.screen with
  | Boxes | Asked -> capture "boxes-152-after-bank"
  | Warning -> capture "boxes-question-mark-warning"
  | Saving _ when t.clock_ms / 100 mod 2 = 0 -> capture "saving-spinner"
  | Saving _ -> capture "boxes-saving"
  | Saved since when t.clock_ms - since < saved_typing_ms ->
      capture "message-saved-start-frame-183"
  | Saved _ -> capture "message-saved-frame-152"
  | Main_menu -> capture "main-menu"

let tick t =
  t.clock_ms <- t.clock_ms + 1;
  match t.screen with
  | Saving since when t.clock_ms - since >= t.saving_ms ->
      t.screen <- Saved t.clock_ms
  | _ -> ()

let frame t : Wire.frame =
  { seq = t.clock_ms; t_ms = float_of_int t.clock_ms; probes = probes t }

let react t (b : Wire.button) =
  t.presses <- b :: t.presses;
  match (b, t.screen) with
  | Start, Boxes -> t.screen <- Asked
  | A, Asked -> t.screen <- Warning
  | A, Warning -> t.screen <- Saving t.clock_ms
  | A, Saved _ -> t.screen <- Main_menu
  | _ -> ()

let rec run_frames t ms pred =
  if ms <= 0 then None
  else (
    tick t;
    let f = frame t in
    if pred f then Some f else run_frames t (ms - 1) pred)

let submit t (commands : Wire.command list) : Wire.batch_done =
  List.iter
    (fun (c : Wire.command) ->
      match c with
      | Press { buttons; hold_ms; cooldown_ms; _ } ->
          List.iter (react t) buttons;
          ignore (run_frames t (hold_ms + cooldown_ms) (fun _ -> false))
      | Wait { wait_ms } -> ignore (run_frames t wait_ms (fun _ -> false)))
    commands;
  { batch_id = "scripted"; seq = t.clock_ms; t_ms = float_of_int t.clock_ms }

let await t pred timeout_ms : Effects.awaited =
  let now = frame t in
  if pred now then Holds now
  else
    match run_frames t timeout_ms pred with
    | Some f -> Holds f
    | None -> Timeout

type console = {
  submit : Wire.command list -> Wire.batch_done;
  await : (Effects.measurements -> bool) -> int -> Effects.awaited;
  now : unit -> float;
  read : unit -> Wire.frame;
}

let handle (c : console) f =
  let open Effect.Deep in
  try_with f ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : unit -> a) =
            Some (fun (k : (a, _) continuation) -> continue k (v ()))
          in
          match eff with
          | Effects.Submit commands -> answer (fun () -> c.submit commands)
          | Effects.Await (pred, timeout_ms) ->
              answer (fun () -> c.await pred timeout_ms)
          | Effects.Now -> answer c.now
          | Effects.Read -> answer (fun () -> Some (c.read ()))
          | _ -> None);
    }

let scripted t =
  {
    submit = submit t;
    await = await t;
    now = (fun () -> float_of_int t.clock_ms);
    read = (fun () -> frame t);
  }

let save ~saving_ms =
  let t =
    { clock_ms = 0; screen = Boxes; presses = []; logs = []; saving_ms }
  in
  let result =
    handle (scripted t) (fun () ->
        Pokemon_home.Home_bank.save ~log:(fun l -> t.logs <- l :: t.logs))
  in
  (t, result)

let show_presses ps = String.concat " " (List.map Wire.string_of_button ps)
let show_lines = String.concat " | "

let test_warning_then_long_save _ =
  let t, result = save ~saving_ms:20_000 in
  assert_that result is_ok;
  assert_that (List.rev t.presses)
    (equal_to ~printer:show_presses [ Start; A; A; A ]);
  assert_that (List.rev t.logs)
    (equal_to ~printer:show_lines
       [
         "HOME warns that '?' Pokémon will reach fewer games after saving \
          (while saving); accepted.";
         "Saving.";
         "Saved.";
       ]);
  assert_that t.screen (equal_to Main_menu)

let test_save_never_ends _ =
  let t, result = save ~saving_ms:200_000 in
  assert_that result
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "Pokémon HOME showed neither the saved banner nor its main menu in \
           90 s; left open, whether it saved is unknown"));
  assert_that (List.rev t.presses)
    (equal_to ~printer:show_presses [ Start; A; A ])

(* Console A's save in 2026-12-10-01-dex-sync-testing-7
   (fixtures/run_1210_7.save.probes.jsonl.gz, cut from its wire log: the
   banner, arrow and main-menu probes at each change, 93.0-110.0 s, the
   arrow's columns dropped). HOME's prompt to save (two lines) until 95.9 s,
   when the saving banner typed its first line alone for 0.16 s; the saved
   banner from 107.6 s, its arrow from 107.8 s. Frames reach the program
   about 0.35 s late: that run's first read after + and A was the prompt's
   frame of 95.8 s, so the replay's + and A end at 95.8 s. That run pressed
   its A on the saving banner's first line. *)
let replay_frames =
  Image_probe_fixtures.read_image_probes "run_1210_7.save.probes.jsonl"
  |> List.map (fun (image, probes) ->
         (Scanf.sscanf image "t_ms=%f" Fun.id, probes))
  |> Array.of_list

module Float_order = struct
  type t = float

  let compare = Float.compare
  let show = string_of_float
end

let replay_start_ms = 93_500.
let replay_arrow_ms = 107_800.

type replay = {
  mutable clock : float;
  mutable pressed : (Wire.button * float) list;
}

let replay_index r =
  let last = ref 0 in
  Array.iteri (fun i (t, _) -> if t <= r.clock then last := i) replay_frames;
  !last

let replay_frame i : Wire.frame =
  let t_ms, probes = replay_frames.(i) in
  { seq = i; t_ms; probes }

let replay_submit r (commands : Wire.command list) : Wire.batch_done =
  List.iter
    (fun (c : Wire.command) ->
      match c with
      | Press { buttons; hold_ms; cooldown_ms; _ } ->
          r.pressed <- List.map (fun b -> (b, r.clock)) buttons @ r.pressed;
          r.clock <- r.clock +. float_of_int (hold_ms + cooldown_ms)
      | Wait { wait_ms } -> r.clock <- r.clock +. float_of_int wait_ms)
    commands;
  { batch_id = "replay"; seq = replay_index r; t_ms = r.clock }

(* The frame showing now, then each later one until the timeout; the last
   frame stays on screen. *)
let replay_await r pred timeout_ms : Effects.awaited =
  let deadline = r.clock +. float_of_int timeout_ms in
  let rec go i =
    let f = replay_frame i in
    if pred f then Effects.Holds f
    else if
      i + 1 < Array.length replay_frames
      && fst replay_frames.(i + 1) <= deadline
    then (
      r.clock <- fst replay_frames.(i + 1);
      go (i + 1))
    else (
      r.clock <- deadline;
      Effects.Timeout)
  in
  go (replay_index r)

let replayed r =
  {
    submit = replay_submit r;
    await = replay_await r;
    now = (fun () -> r.clock);
    read = (fun () -> replay_frame (replay_index r));
  }

let test_replay_types_first_line _ =
  let r = { clock = replay_start_ms; pressed = [] } in
  let logs = ref [] in
  let result =
    handle (replayed r) (fun () ->
        Pokemon_home.Home_bank.save ~log:(fun l -> logs := l :: !logs))
  in
  assert_that result is_ok;
  assert_that
    (List.rev_map fst r.pressed)
    (equal_to ~printer:show_presses [ Start; A; A ]);
  assert_that
    (snd (List.hd r.pressed))
    (ge (module Float_order) replay_arrow_ms)

let () =
  run_test_tt_main
    ("home_save"
    >::: [
           "the warning, then 20 s of saving" >:: test_warning_then_long_save;
           "a save that never ends: an error at 90 s" >:: test_save_never_ends;
           "console A's save: no A on the saving banner's first line"
           >:: test_replay_types_first_line;
         ])
