(* Party_summary.read on a scripted party (Scripted_party, the summaries the
   party menu opens on a six-member party): a level and moves read only for
   the species asked for, in the one pass; none for an egg. *)

open Frlg_actions
open Matchers
module S = Frlg_overworld_fixtures.Scripted_screen
module Party = Frlg_overworld_fixtures.Scripted_party

type member = Room_policy.member = {
  slot : int;
  species : string;
  level : int option;
  moves : string list option;
}
[@@deriving test_matcher, show]

let six =
  Party.
    [
      member "BLASTOISE" 59 ~moves:[ "BITE"; "STRENGTH"; "SURF"; "BLIZZARD" ];
      member "EEVEE" 25 ~moves:[ "GROWL"; "QUICK ATTACK" ];
      member "PIDGEY" 24 ~moves:[ "GUST"; "FLY" ];
      member "ODDISH" 12 ~moves:[ "ABSORB"; "CUT" ];
      member "LAPRAS" 25 ~moves:[ "MIST"; "BODY SLAM" ];
      member "MAGIKARP" 5 ~moves:[ "SPLASH" ];
    ]

(* Pidgey's level and moves only: the members read and the screen. *)
let read_pidgey () =
  let screen = S.create ~react:(Party.react six) () in
  let read = ref [] in
  let pidgey s = s = "pidgey" in
  ignore
    (S.run screen (fun () ->
         Menu_input.run (fun () ->
             read :=
               Party_summary.read ~log:ignore ~read_level:pidgey
                 ~read_moves:pidgey ())));
  (!read, screen)

let unread slot species =
  match_member
    ~slot:(equal_to ~printer:string_of_int slot)
    ~species:(equal_to ~printer:Fun.id species)
    ~level:(equal_to ~printer:[%show: int option] None)
    ~moves:(equal_to ~printer:[%show: string list option] None)

let test_pidgey_read _ =
  let members, _ = read_pidgey () in
  assert_that (List.nth members 2)
    (match_member
       ~slot:(equal_to ~printer:string_of_int 3)
       ~species:(equal_to ~printer:Fun.id "pidgey")
       ~level:(equal_to ~printer:[%show: int option] (Some 24))
       ~moves:
         (equal_to ~printer:[%show: string list option]
            (Some [ "gust"; "fly" ])))

let test_others_species_only _ =
  let members, _ = read_pidgey () in
  assert_that
    (List.filter (fun m -> m.species <> "pidgey") members)
    (elements_are
       [
         unread 1 "blastoise";
         unread 2 "eevee";
         unread 4 "oddish";
         unread 5 "lapras";
         unread 6 "magikarp";
       ])

(* To the moves page and back: two RIGHT, two LEFT, on Pidgey's alone. *)
let test_moves_page_once _ =
  let _, screen = read_pidgey () in
  assert_that
    (Party.count screen Wire.Right)
    (equal_to ~printer:string_of_int 2)

let test_menu_opened_once _ =
  let _, screen = read_pidgey () in
  assert_that
    (Party.count screen Wire.Start)
    (equal_to ~printer:string_of_int 1)

let all _ = true

let test_egg_no_more_pages _ =
  assert_that
    (Party_summary.reads_more_pages all Party_species.egg)
    (equal_to false)

let test_member_as_asked _ =
  assert_that (Party_summary.reads_more_pages all "lapras") (equal_to true)

let () =
  OUnit2.run_test_tt_main
    OUnit2.(
      "party_summary: only pidgey's level and moves"
      >::: [
             "pidgey's level and moves read" >:: test_pidgey_read;
             "the others: species only" >:: test_others_species_only;
             "the moves page turned to once" >:: test_moves_page_once;
             "the start menu opened once" >:: test_menu_opened_once;
             "an egg: no page past its info page" >:: test_egg_no_more_pages;
             "a member: its pages as asked" >:: test_member_as_asked;
           ])
