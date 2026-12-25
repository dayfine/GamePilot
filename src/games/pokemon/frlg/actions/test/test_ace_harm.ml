(* Ace_harm on two readings of a party and boxes: the same, and each kind of
   difference the code could leave. *)

open Frlg_actions
module H = Ace_harm

let mon ?(level = Some 25) ?(shiny = Some false) box position species :
    Box_census_steps.entry =
  {
    box;
    walked = box;
    slot = position;
    position;
    species = Some species;
    level;
    shiny;
  }

let venusaur = mon ~level:(Some 84) ~shiny:(Some true) (-1) 0 "venusaur"
let eevee = mon ~shiny:(Some true) 1 3 "eevee"

(* 0x0351, which the census leaves unread. *)
let glitch : Box_census_steps.entry =
  { (mon ~level:None ~shiny:None 3 0 "") with species = None }

let before = [ venusaur; eevee; glitch ]

let check ?(kept = Some before) after =
  let readings = ref (Option.to_list kept @ [ after ]) in
  let steps : H.game_steps =
    {
      read_all =
        (fun () ->
          let l = List.hd !readings in
          readings := List.tl !readings;
          l);
    }
  in
  let kept_ref = ref None in
  match
    if kept <> None then H.read_before steps ~kept:kept_ref;
    H.check_after steps ~log:ignore ~kept:kept_ref
  with
  | () -> "ok"
  | exception Menu_input.Action_failed c -> c.code ^ ": " ^ c.detail

let case name input expectation : Table_test.case = { name; input; expectation }

let cases =
  [
    case
      "every slot as before, 0x0351 unread both times, walked from another box"
      (fun () -> check [ glitch; { eevee with walked = 9 }; venusaur ])
      "ok";
    case "a shiny whose star is gone"
      (fun () -> check [ venusaur; { eevee with shiny = Some false }; glitch ])
      "ace_pokemon_changed: Box 1 slot 4: eevee Lv 25 shiny, now eevee Lv 25 \
       not shiny";
    case "another species, and another level"
      (fun () ->
        check
          [
            { venusaur with level = Some 1 };
            { eevee with species = Some "ditto" };
            glitch;
          ])
      "ace_pokemon_changed: party 1: venusaur Lv 84 shiny, now venusaur Lv 1 \
       shiny; Box 1 slot 4: eevee Lv 25 shiny, now ditto Lv 25 shiny";
    case "a Pokemon gone, and one that was not there"
      (fun () -> check [ venusaur; glitch; mon 14 29 "mew" ])
      "ace_pokemon_changed: Box 1 slot 4: eevee Lv 25 shiny, now empty; Box 14 \
       slot 30: empty, now mew Lv 25 not shiny";
    case "a species that no longer reads"
      (fun () -> check [ venusaur; { eevee with species = None }; glitch ])
      "ace_pokemon_changed: Box 1 slot 4: eevee Lv 25 shiny, now unread Lv 25 \
       shiny";
    case "a Bad EGG in an empty slot of Box 13"
      (fun () -> check (mon ~level:None ~shiny:None 13 7 "egg" :: before))
      "ace_pokemon_changed: Box 13 slot 8: empty, now egg Lv ? star unread";
    case "an egg where a Pokemon was"
      (fun () -> check ~kept:(Some [ mon 13 7 "mew" ]) [ mon 13 7 "egg" ])
      "ace_pokemon_changed: Box 13 slot 8: mew Lv 25 not shiny, now egg Lv 25 \
       not shiny";
    case "no reading before the code"
      (fun () -> check ~kept:None before)
      "ace_no_reading_before: the Pokemon were not read before the code";
  ]

let () = Table_test.run "ace_harm" cases
