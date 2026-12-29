(* The party's cards on the ship's menu: names, HP, SP and money, against the
   numbers read by eye from the captures (fixtures/cards.probes.jsonl). *)

open OUnit2
open Matchers
open Octopath0_readers

let cast = Captured_party.cast

type member =
  (Character.t
  [@printer
    fun out who ->
      Format.pp_print_string out ((fun (c : Character.t) -> c.name) who)])
[@@deriving show]

type place =
  (Party_place.t
  [@printer fun out at -> Format.pp_print_string out (Party_place.text at)])
[@@deriving show]

type points = Party_cards.points = { now : int; most : int } [@@deriving show]

type card = Party_cards.card = { member : member; hp : points; sp : points }
[@@deriving show]

(* The captures, and a colour-shifted copy of each: both read the same. *)
let fixtures = [ "cards"; "cards_shifted" ]

let on image read matcher _ =
  let measured images =
    List.assoc_opt image images
    |> Option.map (fun probes : Effects.measurements ->
           { seq = 0; t_ms = 0.; probes })
  in
  let reads_in fixture =
    assert_that
      (Wire.read_image_probes ("fixtures/" ^ fixture ^ ".probes.jsonl"))
      (is_ok_and_holds
         (matching
            ~msg:(image ^ " is not in the fixture " ^ fixture)
            measured (field read matcher)))
  in
  List.iter reads_in fixtures

(* The cards when everyone stands in the captured party's order, with these HP
   and SP: each (now, most). *)
let cards numbers =
  let card place member ((hp, most_hp), (sp, most_sp)) =
    ( place,
      {
        member;
        hp = { now = hp; most = most_hp };
        sp = { now = sp; most = most_sp };
      } )
  in
  let placed =
    List.combine Party_place.all (List.combine cast.members numbers)
  in
  is_some_and
    (equal_to ~printer:[%show: (place * card) list]
       (List.map (fun (place, (member, n)) -> card place member n) placed))

let tests : test list =
  [
    "four hurt"
    >:: on "menu/main-four-hurt.jpg" (Party_cards.cards ~cast)
          (cards
             [
               ((634, 2191), (109, 119));
               ((1905, 1905), (160, 160));
               ((1961, 1961), (111, 112));
               ((1822, 1822), (112, 112));
               ((724, 2350), (77, 80));
               ((1634, 1634), (98, 98));
               ((0, 1812), (150, 156));
               ((691, 1910), (127, 127));
             ]);
    "one down, one revived"
    >:: on "menu/two-down.jpg" (Party_cards.cards ~cast)
          (cards
             [
               ((711, 2191), (80, 119));
               ((1905, 1905), (136, 160));
               ((0, 1961), (101, 112));
               ((1822, 1822), (112, 112));
               ((1617, 2350), (80, 80));
               ((1634, 1634), (98, 98));
               ((1812, 1812), (147, 156));
               ((1910, 1910), (127, 127));
             ]);
    "the front healed"
    >:: on "menu/front-healed.jpg" (Party_cards.cards ~cast)
          (cards
             [
               ((2175, 2191), (56, 119));
               ((1905, 1905), (112, 160));
               ((1961, 1961), (101, 112));
               ((1822, 1822), (112, 112));
               ((2350, 2350), (80, 80));
               ((1634, 1634), (98, 98));
               ((1812, 1812), (147, 156));
               ((1910, 1910), (127, 127));
             ]);
    "a plum used from the bag"
    >:: on "menu/plum-used.jpg" (Party_cards.cards ~cast)
          (cards
             [
               ((2175, 2191), (96, 119));
               ((1905, 1905), (112, 160));
               ((1961, 1961), (101, 112));
               ((1822, 1822), (112, 112));
               ((2350, 2350), (80, 80));
               ((1634, 1634), (98, 98));
               ((1812, 1812), (147, 156));
               ((1910, 1910), (127, 127));
             ]);
    "two members swapped"
    >:: on "menu/formation-swapped.jpg"
          (fun m -> Option.map (List.map snd) (Party_cards.members ~cast m))
          (is_some_and
             (equal_to ~printer:[%show: member list]
                [
                  Captured_party.bi_wu_si;
                  Captured_party.xi_ya_sha;
                  Captured_party.dai_li_ti_ya;
                  Captured_party.hai_de_ni;
                  Captured_party.ou_er_bei_ke;
                  Captured_party.ke_er_sa_si;
                  Captured_party.fen_en;
                  Captured_party.kosmos;
                ]));
    "the money in the main menu"
    >:: on "menu/main-four-hurt.jpg" (Party_cards.money ~cast)
          (is_some_and (equal_to ~printer:string_of_int 248991));
    "the money on the recovery page"
    >:: on "menu/front-healed.jpg" (Party_cards.money ~cast)
          (is_some_and (equal_to ~printer:string_of_int 298991));
    "no money on the formation page"
    >:: on "menu/formation-swapped.jpg" (Party_cards.money ~cast) is_none;
    "no money at sea" >:: on "field/sea.jpg" (Party_cards.money ~cast) is_none;
    "no cards at sea" >:: on "field/sea.jpg" (Party_cards.cards ~cast) is_none;
  ]

let () = run_test_tt_main ("party_cards" >::: tests)
