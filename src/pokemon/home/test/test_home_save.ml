(* Home_bank.save on a scripted HOME whose screens are the reader captures
   (fixtures/home.probes.jsonl): + and A, then HOME's "?" warning until an A,
   then the saving banner for 20 s, its frames alternating with the spinner
   that console A's run 2026-12-05-01-dex-sync-testing-7 took for the warning
   three times, then the saved banner until an A, then the main menu. One
   frame per ms. *)

open OUnit2
open Matchers

let fixtures = Image_probe_fixtures.read_image_probes "home.probes.jsonl"
let capture name = List.assoc ("./" ^ name ^ ".png") fixtures

type screen = Boxes | Asked | Warning | Saving of int | Saved | Main_menu

(* The saving banner with its second line blank: the saved banner. *)
let saved_banner =
  List.map
    (fun (id, r) ->
      if id = "home.banner_line2" then
        ( id,
          Wire.Color_stats
            {
              mean = { r = 253.; g = 253.; b = 253. };
              stddev = { r = 0.; g = 0.; b = 0. };
            } )
      else (id, r))
    (capture "boxes-saving")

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
  | Saved -> saved_banner
  | Main_menu -> capture "main-menu"

let tick t =
  t.clock_ms <- t.clock_ms + 1;
  match t.screen with
  | Saving since when t.clock_ms - since >= t.saving_ms -> t.screen <- Saved
  | _ -> ()

let frame t : Wire.frame =
  { seq = t.clock_ms; t_ms = float_of_int t.clock_ms; probes = probes t }

let react t (b : Wire.button) =
  t.presses <- b :: t.presses;
  match (b, t.screen) with
  | Start, Boxes -> t.screen <- Asked
  | A, Asked -> t.screen <- Warning
  | A, Warning -> t.screen <- Saving t.clock_ms
  | A, Saved -> t.screen <- Main_menu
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

let handle t f =
  let open Effect.Deep in
  try_with f ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : unit -> a) =
            Some (fun (k : (a, _) continuation) -> continue k (v ()))
          in
          match eff with
          | Effects.Submit commands -> answer (fun () -> submit t commands)
          | Effects.Await (pred, timeout_ms) ->
              answer (fun () -> await t pred timeout_ms)
          | Effects.Now -> answer (fun () -> float_of_int t.clock_ms)
          | Effects.Read -> answer (fun () -> Some (frame t))
          | _ -> None);
    }

let save ~saving_ms =
  let t =
    { clock_ms = 0; screen = Boxes; presses = []; logs = []; saving_ms }
  in
  let result =
    handle t (fun () ->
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

let () =
  run_test_tt_main
    ("home_save"
    >::: [
           "the warning, then 20 s of saving" >:: test_warning_then_long_save;
           "a save that never ends: an error at 90 s" >:: test_save_never_ends;
         ])
