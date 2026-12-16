(* Unit tests for Bdsp_actions.Fly.
   Fakes stand in for the daemon effect handler: an Effect.Deep handler feeds
   synthetic X-menu (with a non-slot-0 tile selected) and fade frames while
   recording every submitted Wire.Press command with its hold and cooldown
   durations. *)

open OUnit2
open Matchers
open Bdsp_actions

type recorded_press = {
  buttons : Wire.button list;
  hold_ms : int;
  cooldown_ms : int;
}

let cs (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let x_menu_town_map_frame ~t_ms : Effects.measurements =
  let white = cs (245., 245., 245.) (2., 2., 2.) in
  let highlight = cs (215., 110., 95.) (25., 25., 25.) in
  let cross = cs (160., 150., 145.) (45., 40., 35.) in
  {
    Wire.seq = 1;
    t_ms;
    probes =
      [
        ("bdsp_menu_cross", cross);
        ("bdsp_menu_l0", highlight);
        ("bdsp_menu_l1", white);
        ("bdsp_menu_l2", white);
        ("bdsp_menu_l3", white);
        ("bdsp_menu_l4", white);
      ];
  }

let black_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 2;
    t_ms;
    probes = [ ("start_game.black", cs (5., 5., 5.) (1., 1., 1.)) ];
  }

let clear_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 3;
    t_ms;
    probes = [ ("start_game.black", cs (200., 200., 200.) (10., 10., 10.)) ];
  }

let every_100_ms make ~from ~until =
  List.init
    (int_of_float ((until -. from) /. 100.) + 1)
    (fun i -> make ~t_ms:(from +. (100. *. float_of_int i)))

let run_scripted frames f =
  let queue = Queue.of_seq (List.to_seq frames) in
  let now = ref 0. in
  let presses = ref [] in
  let record_cmds cmds =
    List.iter
      (function
        | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
            presses := { buttons; hold_ms; cooldown_ms } :: !presses
        | Wire.Wait _ -> ())
      cmds
  in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            let ids = List.map (fun (s : Wire.probe_spec) -> s.id) specs in
            Effect.Deep.continue k ids)
    | Effects.Unsubscribe ids -> Some (fun k -> Effect.Deep.continue k ids)
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !now)
    | Effects.Submit cmds ->
        Some
          (fun k ->
            record_cmds cmds;
            now := !now +. 100.;
            Effect.Deep.continue k { Wire.batch_id = "b"; seq = 1; t_ms = !now })
    | Effects.Await (pred, timeout_ms) ->
        Some
          (fun k ->
            let deadline = !now +. float_of_int timeout_ms in
            let rec next () =
              match Queue.take_opt queue with
              | None ->
                  now := deadline;
                  Effects.Timeout
              | Some (m : Effects.measurements) ->
                  now := m.t_ms;
                  if pred m then Effects.Holds m else next ()
            in
            Effect.Deep.continue k (next ()))
    | _ -> None
  in
  let res = Effect.Deep.try_with f () { effc } in
  (res, List.rev !presses)

let full_picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let result_printer = function Ok () -> "Ok ()" | Error e -> "Error " ^ e

module Int_ord = struct
  include Int

  let show = to_string
end

let fly_clamps_for_at_least_3500_ms _ =
  let frames =
    every_100_ms x_menu_town_map_frame ~from:100. ~until:500.
    @ every_100_ms black_frame ~from:600. ~until:900.
    @ every_100_ms clear_frame ~from:1000. ~until:1400.
  in
  let res, presses =
    run_scripted frames (fun () ->
        Fly.fly_to ~log:ignore ~picture:full_picture Fly.oreburgh_city ())
  in
  assert_that res (equal_to ~printer:result_printer (Ok ()));
  let first_press btn = List.find_opt (fun p -> p.buttons = [ btn ]) presses in
  let at_least n = is_some_and (ge (module Int_ord) n) in
  assert_that
    (Option.map (fun p -> p.cooldown_ms) (first_press Wire.Plus))
    (at_least 3000);
  assert_that
    (Option.map (fun p -> p.hold_ms) (first_press Wire.Up))
    (at_least 3500);
  assert_that
    (Option.map (fun p -> p.hold_ms) (first_press Wire.Left))
    (at_least 3500)

let unknown_town_rejected _ =
  let res = Fly.fly_to ~log:ignore ~picture:full_picture "Pallet Town" () in
  assert_that res
    (equal_to ~printer:result_printer
       (Error "Fly.fly_to: unknown Sinnoh destination Pallet Town"))

let () =
  run_test_tt_main
    ("fly"
    >::: [
           "clamps top-left for at least 3500 ms and tolerates selected tile"
           >:: fly_clamps_for_at_least_3500_ms;
           "unknown town rejected" >:: unknown_town_rejected;
         ])
