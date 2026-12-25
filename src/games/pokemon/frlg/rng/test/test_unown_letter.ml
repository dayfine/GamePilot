(* Unown_letter on the shiny A caught on the Switch in Monean Chamber, and the
   Tanoby chambers' own slot tables. *)

open OUnit2
open Matchers
open Frlg_rng

let get = function Ok v -> v | Error e -> assert_failure e
let some = function Some v -> v | None -> assert_failure "expected a value"
let text = equal_to ~printer:Fun.id
let caught_pid = 0x1BBAE850
let caught_seed = 0x7458
let caught_advance = 3009
let hardy = 0

let chamber name =
  let db =
    Yojson.Safe.from_file "../../assets/encounter_slots_firered.json"
    |> Encounters_database.of_json |> get
  in
  let location = "tanoby_ruins_" ^ name ^ "_chamber" in
  some (Encounters_database.slots db ~kind:"grass" ~location)

let letters slots =
  String.concat ""
    (List.map Unown_letter.to_string (Unown_letter.of_slots slots))

let chambers =
  [
    ("monean", "a?");
    ("liptoo", "cdhou");
    ("weepth", "eins");
    ("dilford", "jlpqr");
    ("scufib", "fgkty");
    ("rixy", "bmvwx");
    ("viapois", "z!");
  ]

let tests =
  [
    ( "the caught Unown's PID is an A" >:: fun _ ->
      let caught =
        Wild_encounter.pokemon_of_state
          (Rng_state.of_seed ~seed:caught_seed ~advance:caught_advance Method1)
          (chamber "monean") ~super_rod:false
      in
      assert_that caught.pokemon.pid
        (equal_to ~printer:(Printf.sprintf "%08X") caught_pid);
      assert_that caught.pokemon.nature (equal_to hardy);
      assert_that
        (Unown_letter.to_string (Unown_letter.of_pid caught_pid))
        (text "a") );
    ( "two bits of each byte, the highest byte first, modulo 28" >:: fun _ ->
      let of_pid pid = Unown_letter.(to_string (of_pid pid)) in
      assert_that (of_pid 0xFCFDFEFF) (text "?");
      assert_that (of_pid 0x01020300) (text "y");
      assert_that (of_pid 0x01000000) (text "i") );
    ( "every letter reads back from its text" >:: fun _ ->
      let texts = List.map Unown_letter.to_string Unown_letter.all in
      assert_that (String.concat "" texts) (text "abcdefghijklmnopqrstuvwxyz!?");
      assert_that
        (List.filter_map Unown_letter.of_string texts)
        (equal_to Unown_letter.all);
      assert_that (Unown_letter.of_string "A") is_none;
      assert_that
        (List.filter_map
           Unown_letter.(fun l -> of_species (species l))
           Unown_letter.all)
        (equal_to Unown_letter.all);
      assert_that (Unown_letter.of_species "unown") is_none );
    ( "the seven chambers give their letters" >:: fun _ ->
      assert_that
        (List.map (fun (name, _) -> (name, letters (chamber name))) chambers)
        (equal_to chambers) );
  ]

let () = run_test_tt_main ("unown letter" >::: tests)
