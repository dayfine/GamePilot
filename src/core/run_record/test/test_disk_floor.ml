(* Free-space floor checks (Run_record.Disk_floor): parsing POSIX [df -kP]
   output across macOS and Linux layouts, boundary classification in [judge],
   pre-run gating in [check] using a fake [free_bytes] probe and fake [getenv]
   in place of host disk and environment state, and a live [free_bytes] probe
   on a temp folder. *)

open OUnit2
open Matchers
module D = Run_record.Disk_floor

type status = D.status =
  | Ok of { free_gib : float }
  | Low of { free_gib : float; warn_gib : float }
  | Full of { free_gib : float; refuse_gib : float }
  | Unknown of string
[@@deriving show]

let gib n = Int64.mul (Int64.of_int n) 1_073_741_824L
let no_env _ = None

let parse_ok name input expected =
  name >:: fun _ ->
  assert_that
    (D.parse_df_k_output input)
    (is_ok_and_holds (equal_to ~printer:Int64.to_string expected))

let parse_err name input =
  name >:: fun _ -> assert_that (D.parse_df_k_output input) is_error

let parse_cases =
  [
    parse_ok "macOS df -kP output"
      "Filesystem   1024-blocks      Used Available Capacity  Mounted on\n\
       /dev/disk3s5   482746452 384803136  62068552    87%    \
       /System/Volumes/Data\n"
      (Int64.mul 62068552L 1024L);
    parse_ok "Linux GNU df -kP output"
      "Filesystem     1024-blocks      Used Available Capacity Mounted on\n\
       /dev/sda1        100663296  40000000  55000000      43% /\n"
      (Int64.mul 55000000L 1024L);
    parse_ok "mount point containing spaces"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/disk4s1 100000 20000 80000 20% /Volumes/My Backup Drive\n"
      (Int64.mul 80000L 1024L);
    parse_ok "wrapped long device path"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/mapper/vg0-root_very_long_name\n\
      \              100000 20000 80000 20% /\n"
      (Int64.mul 80000L 1024L);
    parse_ok "filesystem name containing a space"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       map auto_home 0 0 0 100% /home\n"
      0L;
    parse_ok "ext4 negative available clamped to zero"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/sda1 100000 100512 -512 101% /\n"
      0L;
    parse_ok "CRLF line endings"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\r\n\
       /dev/sda1 100000 20000 80000 20% /\r\n"
      (Int64.mul 80000L 1024L);
    parse_err "empty output" "";
    parse_err "header only"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n";
    parse_err "missing column"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/sda1 100 20 80%\n";
    parse_err "non-numeric available column"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/sda1 100 20 nope 80% /\n";
    parse_err "missing mount point"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/sda1 100 20 80 20%\n";
    parse_err "missing filesystem column"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       100 20 80 20% /\n";
    parse_err "overflow on huge available count"
      "Filesystem 1024-blocks Used Available Capacity Mounted on\n\
       /dev/sda1 100 0 9999999999999999 0% /\n";
  ]

let judge_case name ?warn_gib ?refuse_gib bytes expected =
  name >:: fun _ ->
  assert_that
    (D.judge ?warn_gib ?refuse_gib bytes)
    (equal_to ~printer:show_status expected)

let judge_cases =
  [
    judge_case "above warn floor is Ok" (gib 60) (Ok { free_gib = 60. });
    judge_case "exact 50 GiB boundary is Ok" (gib 50) (Ok { free_gib = 50. });
    ( "one byte below 50 GiB is Low" >:: fun _ ->
      match D.judge (Int64.sub (gib 50) 1L) with
      | Low { warn_gib; _ } -> assert_that warn_gib (equal_to 50.)
      | other ->
          assert_that other
            (equal_to ~printer:show_status
               (Low { free_gib = 50.; warn_gib = 50. })) );
    judge_case "exact 10 GiB boundary is Low" (gib 10)
      (Low { free_gib = 10.; warn_gib = 50. });
    ( "one byte below 10 GiB is Full" >:: fun _ ->
      match D.judge (Int64.sub (gib 10) 1L) with
      | Full { refuse_gib; _ } -> assert_that refuse_gib (equal_to 10.)
      | other ->
          assert_that other
            (equal_to ~printer:show_status
               (Full { free_gib = 10.; refuse_gib = 10. })) );
    judge_case "zero bytes is Full" 0L
      (Full { free_gib = 0.; refuse_gib = 10. });
    judge_case "custom thresholds" ~warn_gib:20. ~refuse_gib:5. (gib 15)
      (Low { free_gib = 15.; warn_gib = 20. });
  ]

let run_check ?(getenv = no_env) ~free_bytes () =
  let logged = ref [] in
  let res =
    D.check ~free_bytes ~getenv ~runs_dir:"/fake/runs"
      ~log:(fun msg -> logged := msg :: !logged)
      ()
  in
  (res, List.rev !logged)

let check_cases =
  [
    ( "Ok is silent and passes" >:: fun _ ->
      let res, logged =
        run_check ~free_bytes:(fun _ -> Stdlib.Ok (gib 80)) ()
      in
      assert_that res (is_ok_and_holds (equal_to ()));
      assert_that logged (equal_to ~printer:[%show: string list] []) );
    ( "Low logs warning naming runs gc and passes" >:: fun _ ->
      let res, logged =
        run_check ~free_bytes:(fun _ -> Stdlib.Ok (gib 25)) ()
      in
      assert_that res (is_ok_and_holds (equal_to ()));
      assert_that logged
        (elements_are
           [
             all_of
               [
                 contains_substring "25.00 GiB";
                 contains_substring "gamepilot runs gc --apply";
               ];
           ]) );
    ( "Full refuses with error naming runs gc and does not log" >:: fun _ ->
      let res, logged = run_check ~free_bytes:(fun _ -> Stdlib.Ok (gib 4)) () in
      assert_that res
        (is_error_and_holds
           (all_of
              [
                contains_substring "4.00 GiB";
                contains_substring "gamepilot runs gc --apply";
              ]));
      assert_that logged (equal_to ~printer:[%show: string list] []) );
    ( "probe failure logs Unknown and passes without blocking" >:: fun _ ->
      let res, logged =
        run_check ~free_bytes:(fun _ -> Stdlib.Error "df missing") ()
      in
      assert_that res (is_ok_and_holds (equal_to ()));
      assert_that logged (elements_are [ contains_substring "df missing" ]) );
    ( "GAMEPILOT_DISK_FLOOR=off skips probe and passes silently" >:: fun _ ->
      let called = ref false in
      let getenv k = if k = D.off_env then Some "off" else None in
      let free_bytes _ =
        called := true;
        Stdlib.Ok 0L
      in
      let res, logged = run_check ~getenv ~free_bytes () in
      assert_that res (is_ok_and_holds (equal_to ()));
      assert_that !called (equal_to ~printer:string_of_bool false);
      assert_that logged (equal_to ~printer:[%show: string list] []) );
  ]

let live_cases =
  [
    ( "free_bytes on temp dir and nonexistent child" >:: fun _ ->
      let tmp = Filename.get_temp_dir_name () in
      let missing = Filename.concat tmp "gamepilot-disk-floor-nonexistent" in
      if Sys.win32 then
        assert_that (D.free_bytes tmp)
          (is_error_and_holds (contains_substring "Windows"))
      else
        let non_negative =
          is_ok_and_holds
            (field (fun b -> b >= 0L) (equal_to ~printer:string_of_bool true))
        in
        assert_that (D.free_bytes tmp) non_negative;
        assert_that (D.free_bytes missing) non_negative );
  ]

let monitor_cases =
  [
    ( "periodic monitor logs transitions and suppresses repeats within interval"
    >:: fun _ ->
      let current = ref (Stdlib.Ok (gib 80)) in
      let probes = ref 0 in
      let free_bytes _ =
        incr probes;
        !current
      in
      let m =
        D.create_monitor ~interval_s:60. ~free_bytes ~getenv:no_env
          ~runs_dir:"/fake/runs" ()
      in
      assert_that (D.poll_monitor ~now_s:100. m) is_none;
      assert_that !probes (equal_to ~printer:string_of_int 1);
      (* Within 60 s: does not probe again. *)
      current := Stdlib.Ok (gib 20);
      assert_that (D.poll_monitor ~now_s:130. m) is_none;
      assert_that !probes (equal_to ~printer:string_of_int 1);
      (* At 60 s: transitions Ok -> Low and emits warning. *)
      assert_that
        (D.poll_monitor ~now_s:160. m)
        (is_some_and (contains_substring "low disk space"));
      assert_that !probes (equal_to ~printer:string_of_int 2);
      (* Next interval still Low: silent. *)
      assert_that (D.poll_monitor ~now_s:220. m) is_none;
      assert_that !probes (equal_to ~printer:string_of_int 3);
      (* Drops to Full: emits refuse message once. *)
      current := Stdlib.Ok (gib 5);
      assert_that
        (D.poll_monitor ~now_s:280. m)
        (is_some_and (contains_substring "refusing run"));
      assert_that (D.poll_monitor ~now_s:340. m) is_none;
      (* Unknown probe error is silent and does not erase Full state. *)
      current := Stdlib.Error "df failed";
      assert_that (D.poll_monitor ~now_s:400. m) is_none;
      (* Recovers to Ok: emits recovery message once. *)
      current := Stdlib.Ok (gib 70);
      assert_that
        (D.poll_monitor ~now_s:460. m)
        (is_some_and (contains_substring "recovered"));
      assert_that (D.poll_monitor ~now_s:520. m) is_none );
    ( "monitor starting in Low logs immediately on first tick" >:: fun _ ->
      let m =
        D.create_monitor ~interval_s:60.
          ~free_bytes:(fun _ -> Stdlib.Ok (gib 20))
          ~getenv:no_env ~runs_dir:"/fake/runs" ()
      in
      assert_that
        (D.poll_monitor ~now_s:0. m)
        (is_some_and (contains_substring "20.00 GiB")) );
    ( "monitor with GAMEPILOT_DISK_FLOOR=off never probes" >:: fun _ ->
      let probes = ref 0 in
      let getenv k = if k = D.off_env then Some "off" else None in
      let free_bytes _ =
        incr probes;
        Stdlib.Ok 0L
      in
      let m = D.create_monitor ~free_bytes ~getenv ~runs_dir:"/fake/runs" () in
      assert_that (D.poll_monitor ~now_s:0. m) is_none;
      assert_that (D.poll_monitor ~now_s:120. m) is_none;
      assert_that !probes (equal_to ~printer:string_of_int 0) );
  ]

let () =
  run_test_tt_main
    ("disk_floor"
    >::: [
           "parse_df_k_output" >::: parse_cases;
           "judge" >::: judge_cases;
           "check" >::: check_cases;
           "monitor" >::: monitor_cases;
           "live" >::: live_cases;
         ])
