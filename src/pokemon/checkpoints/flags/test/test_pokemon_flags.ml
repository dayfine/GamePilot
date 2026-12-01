(* Pokemon_flags: the Pokémon flags of gamepilot run parsed through Run_flags'
   game hooks, from the real defaults. No fakes: parsing is pure. *)

open OUnit2
open Matchers

(* Re-declared so [ppx_test_matcher] derives [match_checkpoint_flags]: a field
   added to [Pokemon_flags.checkpoint_flags] stops this file compiling until
   each case says what it expects of it. *)
type checkpoint_flags = Pokemon_flags.checkpoint_flags = {
  state : string option;
  port : int;
  log_file : string option;
  party : string;
  center : string option;
  walk : bool;
  end_check_only : bool;
  grind_cap : int option;
}
[@@deriving test_matcher]

let parse = Pokemon_flags.parse Pokemon_flags.defaults
let common (f : Pokemon_flags.flags) = f.game.common
let make_room (f : Pokemon_flags.flags) = f.game.make_room
let text = equal_to ~printer:Fun.id
let flag = equal_to ~printer:string_of_bool

(* The series' runs' flags, as parsed from [args]. *)
let parsed name args matcher =
  name >:: fun _ ->
  assert_that (parse args) (is_ok_and_holds (field common matcher))

(* Whether the series saves in the game after a pass, as parsed from [args]. *)
let saves_after_pass name args expected =
  name >:: fun _ ->
  assert_that (parse args)
    (is_ok_and_holds
       (field
          (fun (f : Pokemon_flags.flags) -> f.save_after_pass)
          (flag expected)))

let refused name args why =
  name >:: fun _ -> assert_that (parse args) (is_error_and_holds (text why))

let () =
  run_test_tt_main
    ("pokemon_flags"
    >::: [
           parsed "no Pokémon flag: the series' defaults, any free port" []
             (match_checkpoint_flags ~state:is_none
                ~port:(equal_to ~printer:string_of_int 0)
                ~log_file:is_none ~party:(text "") ~center:is_none
                ~walk:(flag false) ~end_check_only:(flag false)
                ~grind_cap:is_none);
           ( "no Pokémon flag: no make-room" >:: fun _ ->
             assert_that (parse []) (is_ok_and_holds (field make_room is_none))
           );
           parsed "--party is kept as given" [ "--party"; "a,b" ]
             (field (fun c -> c.party) (text "a,b"));
           parsed "--center names the town" [ "--center"; "pewter" ]
             (field (fun c -> c.center) (is_some_and (text "pewter")));
           parsed "--walk is a switch" [ "--walk" ]
             (field (fun c -> c.walk) (flag true));
           parsed "--end-check-only is a switch" [ "--end-check-only" ]
             (field (fun c -> c.end_check_only) (flag true));
           parsed "--grind-battles takes a positive count"
             [ "--grind-battles"; "4" ]
             (field
                (fun c -> c.grind_cap)
                (is_some_and (equal_to ~printer:string_of_int 4)));
           refused "--grind-battles 0 is refused" [ "--grind-battles"; "0" ]
             "bad --grind-battles 0";
           refused "--grind-battles needs a number"
             [ "--grind-battles"; "many" ]
             "bad --grind-battles many";
           ( "--make-room is the series' own" >:: fun _ ->
             assert_that
               (parse [ "--make-room"; "route-4" ])
               (is_ok_and_holds
                  (field make_room (is_some_and (text "route-4")))) );
           ( "a generic flag is Run_flags' own" >:: fun _ ->
             assert_that
               (parse [ "--runs"; "3" ])
               (is_ok_and_holds
                  (field
                     (fun (f : Pokemon_flags.flags) -> f.runs)
                     (is_some_and (equal_to ~printer:string_of_int 3)))) );
           saves_after_pass "save after a pass by default, on mGBA too" [] true;
           saves_after_pass "--no-save-after-pass turns it off"
             [ "--no-save-after-pass" ] false;
           saves_after_pass "--save-after-pass after the opt-out wins"
             [ "--no-save-after-pass"; "--save-after-pass" ]
             true;
           saves_after_pass "the Switch saves after a pass by default"
             [ "--backend"; "switch" ] true;
           parsed "a generic flag leaves the Pokémon flags alone"
             [ "--runs"; "3" ]
             (field (fun c -> c.party) (text ""));
           ( "a checkpoint run's defaults: no state, log or party; the \
              program's port"
           >:: fun _ ->
             assert_that Pokemon_flags.checkpoint_defaults
               (match_checkpoint_flags ~state:is_none ~port:__ ~log_file:is_none
                  ~party:(text "") ~center:is_none ~walk:(flag false)
                  ~end_check_only:(flag false) ~grind_cap:is_none) );
         ])
