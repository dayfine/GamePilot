(* The party's cards on the ship's menu: names, HP, SP and money, against the
   numbers read by eye from the captures (fixtures/cards.probes.jsonl). *)

open OUnit2
open Matchers
open Octopath0_readers

type member =
  (Party_member.t
  [@printer fun out who -> Format.pp_print_string out (Party_member.name who)])
[@@deriving show]

type place =
  (Party_member.place
  [@printer
    fun out at -> Format.pp_print_string out (Party_member.place_text at)])
[@@deriving show]

type points = Party_cards.points = { now : int; most : int } [@@deriving show]

type card = Party_cards.card = { member : member; hp : points; sp : points }
[@@deriving show]

let images = Wire.read_image_probes "fixtures/cards.probes.jsonl"

let on image read matcher _ =
  let measured images =
    List.assoc_opt image images
    |> Option.map (fun probes : Effects.measurements ->
           { seq = 0; t_ms = 0.; probes })
  in
  assert_that images
    (is_ok_and_holds
       (matching
          ~msg:(image ^ " is not in the fixture")
          measured (field read matcher)))

let most : Party_member.t -> int * int = function
  | Healer -> (2191, 119)
  | Reviver -> (1905, 160)
  | Netter -> (1961, 112)
  | Netter_reserve -> (1822, 112)
  | Decoy -> (2350, 80)
  | Thief -> (1634, 98)
  | Collector -> (1812, 156)
  | Collector_reserve -> (1910, 127)

(* Everyone at home with these HP and SP. *)
let cards numbers =
  let card (member, hp, sp) =
    let most_hp, most_sp = most member in
    ( Party_member.home member,
      {
        member;
        hp = { now = hp; most = most_hp };
        sp = { now = sp; most = most_sp };
      } )
  in
  is_some_and
    (equal_to ~printer:[%show: (place * card) list] (List.map card numbers))

let tests : test list =
  [
    "four hurt"
    >:: on "menu/main-four-hurt.jpg" Party_cards.cards
          (cards
             [
               (Healer, 634, 109);
               (Reviver, 1905, 160);
               (Netter, 1961, 111);
               (Netter_reserve, 1822, 112);
               (Decoy, 724, 77);
               (Thief, 1634, 98);
               (Collector, 0, 150);
               (Collector_reserve, 691, 127);
             ]);
    "one down, one revived"
    >:: on "menu/two-down.jpg" Party_cards.cards
          (cards
             [
               (Healer, 711, 80);
               (Reviver, 1905, 136);
               (Netter, 0, 101);
               (Netter_reserve, 1822, 112);
               (Decoy, 1617, 80);
               (Thief, 1634, 98);
               (Collector, 1812, 147);
               (Collector_reserve, 1910, 127);
             ]);
    "the front healed"
    >:: on "menu/front-healed.jpg" Party_cards.cards
          (cards
             [
               (Healer, 2175, 56);
               (Reviver, 1905, 112);
               (Netter, 1961, 101);
               (Netter_reserve, 1822, 112);
               (Decoy, 2350, 80);
               (Thief, 1634, 98);
               (Collector, 1812, 147);
               (Collector_reserve, 1910, 127);
             ]);
    "a plum used from the bag"
    >:: on "menu/plum-used.jpg" Party_cards.cards
          (cards
             [
               (Healer, 2175, 96);
               (Reviver, 1905, 112);
               (Netter, 1961, 101);
               (Netter_reserve, 1822, 112);
               (Decoy, 2350, 80);
               (Thief, 1634, 98);
               (Collector, 1812, 147);
               (Collector_reserve, 1910, 127);
             ]);
    "two members swapped"
    >:: on "menu/formation-swapped.jpg"
          (fun m -> Option.map (List.map snd) (Party_cards.members m))
          (is_some_and
             (equal_to ~printer:[%show: member list]
                [
                  Party_member.Healer;
                  Reviver;
                  Collector_reserve;
                  Netter_reserve;
                  Decoy;
                  Thief;
                  Collector;
                  Netter;
                ]));
    "the money in the main menu"
    >:: on "menu/main-four-hurt.jpg" Party_cards.money
          (is_some_and (equal_to ~printer:string_of_int 248991));
    "the money on the recovery page"
    >:: on "menu/front-healed.jpg" Party_cards.money
          (is_some_and (equal_to ~printer:string_of_int 298991));
    "no money on the formation page"
    >:: on "menu/formation-swapped.jpg" Party_cards.money is_none;
    "no money at sea" >:: on "field/sea.jpg" Party_cards.money is_none;
    "no cards at sea" >:: on "field/sea.jpg" Party_cards.cards is_none;
  ]

let () = run_test_tt_main ("party_cards" >::: tests)
