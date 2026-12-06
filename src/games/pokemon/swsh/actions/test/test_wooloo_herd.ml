(* Unit tests for Swsh_actions.Wooloo_push and Wooloo_herd: which Wooloo is
   herded, the move toward it, and the herd's loop over a fake frame sequence
   (search, blacklist, the end on a lost field, stall and step limits). *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Herd = Swsh_actions.Wooloo_herd

let wool ?(cut = false) ?(r = 40.) x y : Flock.blob =
  { kind = Wool; x; y; area = 3000.; radius = r; cut }

let player = Push.usual_player

type call = Hold of float * int | Control [@@deriving show]

let field ?player blobs : Herd.look = { on_field = true; wool = blobs; player }
let off_field : Herd.look = { on_field = false; wool = []; player = None }

(* Plays [looks] in turn; [control n] answers the n-th control check. *)
let herd ?(control = fun _ -> true) ?(max_steps = 50) ?(stall_steps = 20) looks
    =
  let looks = ref looks and calls = ref [] and clock = ref 0. in
  let checks = ref 0 in
  let steps : Herd.game_steps =
    {
      look =
        (fun () ->
          match !looks with
          | l :: rest ->
              looks := rest;
              l
          | [] -> failwith "no more frames");
      hold =
        (fun ~heading_deg ~hold_ms ->
          calls := Hold (heading_deg, hold_ms) :: !calls;
          clock := !clock +. float_of_int hold_ms;
          Ok ());
      wait = (fun ms -> clock := !clock +. float_of_int ms);
      in_control =
        (fun () ->
          incr checks;
          calls := Control :: !calls;
          control !checks);
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  let result = Herd.run steps { max_steps; stall_steps } in
  (result, List.rev !calls)

let calls =
  equal_to ~printer:(fun l -> String.concat "; " (List.map show_call l))

let code = function
  | Ok (_ : Herd.summary) -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let codes = equal_to ~printer:Fun.id

let move_of target =
  let m = Push.move_toward ~player target in
  (Push.kind_name m.kind, m.heading_deg, m.hold_ms, m.settle_ms)

let moves =
  equal_to ~printer:(fun (k, h, ms, s) ->
      Printf.sprintf "%s %.0f %d %d" k h ms s)

let test_nearest_skips_cut_and_other_kinds _ =
  let far = wool 400. 200. and near = wool 900. 300. in
  let cut = wool ~cut:true 960. 500. in
  let shirt = { (wool 960. 575.) with kind = Flock.Player } in
  let picked =
    Push.nearest ~player
      (Push.targets ~avoid:(fun _ -> false) [ far; cut; shirt; near ])
  in
  assert_that picked (is_some_and (equal_to near))

let test_avoided_blob_is_not_a_target _ =
  let near = wool 900. 300. and far = wool 400. 200. in
  let avoid (b : Flock.blob) = b.x = near.x in
  assert_that
    (Push.nearest ~player (Push.targets ~avoid [ near; far ]))
    (is_some_and (equal_to far))

let test_sidestep_out_of_its_column _ =
  (* Level with the player and just right of it: step west, out of its way. *)
  assert_that (move_of (wool 1000. 560.)) (moves ("sidestep", 270., 500, 150));
  (* Level with the player and dead centre: step east. *)
  assert_that (move_of (wool 960. 520.)) (moves ("sidestep", 90., 500, 150))

let test_down_below_the_target _ =
  (* Beside its column, its edge plus 90 px is 700, 125 px below the player:
     312 ms south. *)
  assert_that
    (move_of (wool ~r:50. 1200. 560.))
    (moves ("down", 180., 312, 150))

let test_align_then_push _ =
  (* Well below it but 260 px east of it: 650 ms west into its column. *)
  assert_that (move_of (wool 700. 300.)) (moves ("align", 270., 650, 150));
  assert_that (move_of (wool 1300. 300.)) (moves ("align", 90., 850, 150));
  (* Within 45 px of its column: push north and let it roll. *)
  assert_that (move_of (wool 980. 300.)) (moves ("push", 0., 1200, 1200))

let test_hold_is_clamped _ =
  assert_that (Push.hold_for 10.) (equal_to ~printer:string_of_int 250);
  assert_that (Push.hold_for 2000.) (equal_to ~printer:string_of_int 1200)

let test_ends_when_the_field_gives_way _ =
  let result, made = herd [ field [ wool 980. 300. ]; off_field ] in
  assert_that made (calls [ Hold (0., 1200) ]);
  match result with
  | Ok summary ->
      assert_that summary.steps (equal_to ~printer:string_of_int 1);
      assert_that summary.pushes (equal_to ~printer:string_of_int 1);
      assert_that summary.elapsed_ms (equal_to ~printer:string_of_float 2400.)
  | Error c -> assert_failure c.detail

let test_first_frame_off_field_fails _ =
  (* Polled every 250 ms for 5 s: 20 waits, then the 21st look fails. *)
  let result, made = herd (List.init 21 (fun _ -> off_field)) in
  assert_that (code result) (codes "herd_no_field");
  assert_that made (calls [])

let test_waits_out_the_menu_fade _ =
  let result, made =
    herd [ off_field; off_field; field [ wool 980. 300. ]; off_field ]
  in
  assert_that (code result) (codes "ok");
  assert_that made (calls [ Hold (0., 1200) ])

let test_searches_when_nothing_to_herd _ =
  (* Nothing, nothing, nothing, then only a blob cut at the edge: check
     control and back off, sweep west, sweep east, and start over. *)
  let looks =
    [
      field []; field []; field []; field [ wool ~cut:true 5. 400. ]; off_field;
    ]
  in
  let result, made = herd looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       [
         Control;
         Hold (180., 2500);
         Hold (270., 1500);
         Hold (90., 3000);
         Control;
         Hold (180., 2500);
       ])

let test_empty_field_without_control_ends _ =
  let result, made = herd ~control:(fun _ -> false) [ field [] ] in
  assert_that (code result) (codes "ok");
  assert_that made (calls [ Control ])

let test_blacklists_a_target_that_does_not_move _ =
  (* The bucket below the player at the south wall: four sidesteps leave it
     where it was, so its spot is ignored and the far sheep is herded. *)
  let bucket = wool ~r:30. 1000. 700. and sheep = wool 500. 300. in
  let looks =
    List.init 5 (fun _ -> field [ bucket ])
    @ [ field [ bucket; sheep ]; off_field ]
  in
  let result, made = herd looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (List.init 4 (fun _ -> Hold (270., 500)) @ [ Control; Hold (270., 1150) ]))

let test_blacklist_without_control_ends _ =
  let bucket = wool ~r:30. 1000. 700. in
  let control n = n < 1 in
  let result, made = herd ~control (List.init 5 (fun _ -> field [ bucket ])) in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls (List.init 4 (fun _ -> Hold (270., 500)) @ [ Control ]))

(* A sheep that hops between two spots and never gets fewer or pushed. *)
let restless n =
  List.init n (fun i ->
      field [ (if i mod 2 = 0 then wool 1200. 560. else wool 1250. 560.) ])

let test_stalls_without_progress _ =
  let result, made = herd ~stall_steps:3 (restless 4) in
  assert_that (code result) (codes "herd_stalled");
  assert_that (List.length made) (equal_to ~printer:string_of_int 3)

let test_a_push_that_rolls_its_target_is_progress _ =
  (* The second push leaves its sheep where it was, the third finds it gone:
     the stall count starts over, so a limit of 2 is never passed. *)
  let looks =
    [
      field [ wool 980. 300. ];
      field [ wool 960. 310.; wool 400. 100. ];
      field [ wool 950. 200.; wool 300. 100. ];
      off_field;
    ]
  in
  let result, made = herd ~stall_steps:2 looks in
  assert_that (code result) (codes "ok");
  assert_that made (calls (List.init 3 (fun _ -> Hold (0., 1200))))

let test_fewer_wool_is_progress _ =
  (* A sheep hopping between two spots below the player, two far ones: a frame
     with fewer wool than any before is progress; without it the herd stalls. *)
  let a = wool 1200. 560. and c = wool 1250. 560. in
  let b = wool 300. 100. and d = wool 200. 100. in
  let looks third =
    [
      field [ a; b; d ];
      field [ c; b; d ];
      field third;
      field [ c; b ];
      field [ a; b ];
      off_field;
    ]
  in
  let result, _ = herd ~stall_steps:2 (looks [ a; b ]) in
  assert_that (code result) (codes "ok");
  let result, _ = herd ~stall_steps:2 (looks [ a; b; d ]) in
  assert_that (code result) (codes "herd_stalled")

let test_out_of_steps _ =
  let result, made = herd ~max_steps:2 (restless 3) in
  assert_that (code result) (codes "herd_out_of_steps");
  assert_that (List.length made) (equal_to ~printer:string_of_int 2)

(* The reader's frame of the flock at the start: the nearest wool to the
   player's shirt is a Wooloo right ahead of it: push. *)
let fixture =
  Image_probe_fixtures.read_image_probes
    "../../readers/test/fixtures/wooloo.probes.jsonl"

let test_flock_start_frame _ =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = List.assoc "flock-start.jpg" fixture }
  in
  let player =
    Option.fold ~none:Push.usual_player
      ~some:(fun (x, y) -> Push.{ x; y })
      (Flock.player m)
  in
  match
    Push.nearest ~player (Push.targets ~avoid:(fun _ -> false) (Flock.wool m))
  with
  | None -> assert_failure "no target on the flock's frame"
  | Some target ->
      let m = Push.move_toward ~player target in
      assert_that
        (Printf.sprintf "(%.0f, %.0f) %s" target.x target.y
           (Push.kind_name m.kind))
        (equal_to ~printer:Fun.id "(966, 340) push")

let () =
  run_test_tt_main
    ("wooloo_herd"
    >::: [
           "nearest skips cut and other kinds"
           >:: test_nearest_skips_cut_and_other_kinds;
           "avoided blob" >:: test_avoided_blob_is_not_a_target;
           "sidestep" >:: test_sidestep_out_of_its_column;
           "down" >:: test_down_below_the_target;
           "align then push" >:: test_align_then_push;
           "hold clamped" >:: test_hold_is_clamped;
           "ends off field" >:: test_ends_when_the_field_gives_way;
           "first frame off field" >:: test_first_frame_off_field_fails;
           "waits out the menu fade" >:: test_waits_out_the_menu_fade;
           "search" >:: test_searches_when_nothing_to_herd;
           "empty without control" >:: test_empty_field_without_control_ends;
           "blacklist" >:: test_blacklists_a_target_that_does_not_move;
           "blacklist without control" >:: test_blacklist_without_control_ends;
           "stall" >:: test_stalls_without_progress;
           "rolled push is progress"
           >:: test_a_push_that_rolls_its_target_is_progress;
           "fewer wool is progress" >:: test_fewer_wool_is_progress;
           "out of steps" >:: test_out_of_steps;
           "flock start frame" >:: test_flock_start_frame;
         ])
