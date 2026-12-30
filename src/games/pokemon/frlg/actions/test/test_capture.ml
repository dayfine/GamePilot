(* The capture action: its args (pure), its decisions on fake game steps that
   answer each step from a list and records the steps, as the fork's
   test_capture_decisions (PokemonFRLG_AutoStoryCapture_Tests), and the line
   its encounters are read by. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let decoded = function
  | Ok t ->
      Printf.sprintf "%s, pace %s" (Capture_plan.describe t)
        (Grid_geometry.Direction.name t.pace)
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let decode json () = decoded (Capture_plan.decode (obj json))

let decode_hunt json () =
  decoded (Capture_plan.decode_hunt ~action:"wild_rng" (obj json))

let mg02_args =
  {|{"species": "spearow", "catches": 1, "encounters": 50, "balls": 10,
     "pace": "east"}|}

let decoding =
  [
    case "mg-02's catch_spearow" (decode mg02_args)
      "1 spearow, 50 encounters, 10 poke-ball, pace east";
    case "the fork's defaults"
      (decode {|{"species": "rattata"}|})
      "1 rattata, 20 encounters, 99 poke-ball, pace east";
    case "uncaught species with Ultra Balls"
      (decode
         {|{"uncaught": ["voltorb", "spearow", "ekans"], "catches": 2,
            "ball": "ultra-ball", "balls": 20, "pace": "west"}|})
      "2 uncaught species, 20 encounters, 20 ultra-ball, pace west";
    case "a species and uncaught"
      (decode {|{"species": "ekans", "uncaught": []}|})
      "bad_args: capture: species and uncaught: name one";
    case "luxury ball accepted"
      (decode {|{"species": "ekans", "ball": "luxury-ball", "balls": 10}|})
      "1 ekans, 20 encounters, 10 luxury-ball, pace east";
    case "a ball not supported for capture"
      (decode {|{"species": "ekans", "ball": "premier-ball"}|})
      "bad_args: capture: ball is premier-ball, not poke-ball, great-ball, \
       ultra-ball, luxury-ball, master-ball, safari-ball";
    case "no species"
      (decode {|{"catches": 2}|})
      "bad_args: capture: species is missing.";
    case "no catch asked for"
      (decode {|{"species": "rattata", "catches": 0}|})
      "bad_args: capture: catches is 0, not 1..999";
    case "battles by the Sweet Scent of slot 4"
      (decode {|{"species": "oddish", "sweet_scent_slot": 4}|})
      "1 oddish, 20 encounters, 99 poke-ball, Sweet Scent by slot 4, pace east";
    case "a Sweet Scent slot an RNG hunt would ignore"
      (decode_hunt {|{"species": "oddish", "sweet_scent_slot": 4}|})
      "bad_args: wild_rng: sweet_scent_slot is for the capture action only";
    case "a Sweet Scent slot no party has"
      (decode {|{"species": "oddish", "sweet_scent_slot": 7}|})
      "bad_args: capture: sweet_scent_slot is 7, not 1..6";
    case "more catches to pass than to make"
      (decode {|{"uncaught": ["onix"], "catches": 2, "fewest": 3}|})
      "bad_args: capture: fewest is 3, not 0..2";
    case "a weakening move, not ported"
      (decode {|{"species": "rattata", "move": 1}|})
      "bad_args: capture: move: the weakening move is not ported";
  ]

(* What the fake game answers: one encounter per battle (a species or none
   read, a "*" after it for the caught mark), one end per throw; finding an
   encounter fails once they run out. *)
type game = {
  mutable seen : Capture.encounter list;
  mutable throws : Capture.throw_end list;
  mutable trace : string list;
  flees : bool;
}

let note g s = g.trace <- s :: g.trace

let pop_seen g () : Capture.encounter =
  match g.seen with
  | [] -> { species = None; caught = false }
  | s :: rest ->
      g.seen <- rest;
      s

let seen_text (e : Capture.encounter) =
  Option.value e.species ~default:"?" ^ if e.caught then "*" else ""

let pop_throw g () : Capture.throw_end =
  match g.throws with
  | [] -> Throw_failed
  | t :: rest ->
      g.throws <- rest;
      t

let fake_game_steps g : Capture.game_steps =
  {
    find_encounter =
      (fun () ->
        let found = g.seen <> [] in
        note g (if found then "find" else "none");
        found);
    read_encounter =
      (fun () ->
        let s = pop_seen g () in
        note g ("see " ^ seen_text s);
        s);
    flee =
      (fun () ->
        note g "run";
        g.flees);
    throw_ball =
      (fun () ->
        let t = pop_throw g () in
        note g
          (match t with
          | Caught -> "ball: caught"
          | Broke_free -> "ball: free"
          | Fled -> "ball: fled"
          | No_balls -> "ball: none"
          | Player_fainted -> "ball: player fainted"
          | Throw_failed -> "ball: ?");
        t);
    finish_catch =
      (fun d ->
        note g (match d with Party -> "to party" | Pc -> "to PC");
        true);
    log = ignore;
  }

let rattata =
  {
    Capture_plan.target = Species "rattata";
    catches = 1;
    fewest = 1;
    max_encounters = 20;
    max_balls = 5;
    ball = "poke-ball";
    pace = East;
    sweet_scent_slot = None;
    skip_other_shinies = false;
  }

let new_species =
  {
    rattata with
    target = Uncaught [ "voltorb"; "spearow"; "ekans" ];
    catches = 2;
    fewest = 2;
    ball = "ultra-ball";
  }

(* "rattata", None for unread; a trailing "*" for the caught mark. *)
let encounter = function
  | None -> { Capture.species = None; caught = false }
  | Some s when String.ends_with ~suffix:"*" s ->
      { species = Some (String.sub s 0 (String.length s - 1)); caught = true }
  | Some s -> { species = Some s; caught = false }

let decide ?(plan = rattata) ?(party = 2) ?(flees = true) seen throws () =
  let g = { seen = List.map encounter seen; throws; trace = []; flees } in
  let result = Capture.run (fake_game_steps g) plan ~party in
  Printf.sprintf "%s: %s"
    (Capture.message plan result)
    (String.concat ", " (List.rev g.trace))

let decisions =
  [
    case "caught with the first ball"
      (decide [ Some "rattata" ] [ Caught ])
      "Capture: caught 1 rattata (party): 1 encounters, 1 balls thrown, 1 of 1 \
       caught.: find, see rattata, ball: caught, to party";
    case "another species and an unread one are run from"
      (decide [ Some "pidgey"; None; Some "rattata" ] [ Caught ])
      "Capture: caught 1 rattata (party): 3 encounters, 1 balls thrown, 1 of 1 \
       caught.: find, see pidgey, run, find, see ?, run, find, see rattata, \
       ball: caught, to party";
    case "it broke free, then the next ball"
      (decide [ Some "rattata" ] [ Broke_free; Caught ])
      "Capture: caught 1 rattata (party): 1 encounters, 2 balls thrown, 1 of 1 \
       caught.: find, see rattata, ball: free, ball: caught, to party";
    case "a full party sends it to the PC"
      (decide ~party:6 [ Some "rattata" ] [ Caught ])
      "Capture: caught 1 rattata (PC): 1 encounters, 1 balls thrown, 1 of 1 \
       caught.: find, see rattata, ball: caught, to PC";
    case "the ball cap reached in its battle: run"
      (decide
         ~plan:{ rattata with max_balls = 2 }
         [ Some "rattata" ] [ Broke_free; Broke_free ])
      "Capture of rattata: out of balls: 1 encounters, 2 balls thrown, 0 of 1 \
       caught.: find, see rattata, ball: free, ball: free, run";
    case "the bag has no Poke Ball: run"
      (decide [ Some "rattata" ] [ No_balls ])
      "Capture of rattata: out of balls (the bag has no poke-ball): 1 \
       encounters, 0 balls thrown, 0 of 1 caught.: find, see rattata, ball: \
       none, run";
    case "the encounter cap"
      (decide
         ~plan:{ rattata with max_encounters = 2 }
         [ Some "pidgey"; Some "pidgey"; Some "rattata" ]
         [])
      "Capture of rattata: out of encounters: 2 encounters, 0 balls thrown, 0 \
       of 1 caught.: find, see pidgey, run, find, see pidgey, run";
    case "no wild battle" (decide [] [])
      "Capture of rattata: no wild battle started: 0 encounters, 0 balls \
       thrown, 0 of 1 caught.: none";
    case "a run that fails ends it"
      (decide ~flees:false [ Some "pidgey" ] [])
      "Capture of rattata: couldn't run from pidgey: 1 encounters, 0 balls \
       thrown, 0 of 1 caught.: find, see pidgey, run";
    (* mGBA 2026-11-25, Victory Road: Machoke beat Mr. Mime after the ball;
       the capture ends with the battle on, as the fork's PLAYER_FAINTED. *)
    case "the player's Pokemon fainted after a throw ends it, no catch"
      (decide [ Some "rattata" ] [ Broke_free; Player_fainted ])
      "Capture of rattata: the player's Pokemon fainted: 1 encounters, 1 balls \
       thrown, 0 of 1 caught.: find, see rattata, ball: free, ball: player \
       fainted";
    case "a throw with no answer ends it"
      (decide [ Some "rattata" ] [ Throw_failed ])
      "Capture of rattata: the throw didn't end in a catch or at the battle \
       menu: 1 encounters, 0 balls thrown, 0 of 1 caught.: find, see rattata, \
       ball: ?";
    case "new species: a caught one is run from, an unread new one caught"
      (decide ~plan:new_species ~party:6
         [ Some "spearow*"; Some "voltorb"; Some "voltorb*"; None ]
         [ Broke_free; Caught; Caught ])
      "Capture: caught 2 uncaught species (voltorb to the PC, ? to the PC): 4 \
       encounters, 3 balls thrown, 2 of 2 caught.: find, see spearow*, run, \
       find, see voltorb, ball: free, ball: caught, to PC, find, see voltorb*, \
       run, find, see ?, ball: caught, to PC";
    case "new species: no Ultra Ball left"
      (decide ~plan:new_species [ Some "ekans" ] [ No_balls ])
      "Capture of uncaught species: out of balls (the bag has no ultra-ball): \
       1 encounters, 0 balls thrown, 0 of 2 caught.: find, see ekans, ball: \
       none, run";
    case "a caught mark on the named species does not stop its catch"
      (decide [ Some "rattata*" ] [ Caught ])
      "Capture: caught 1 rattata (party): 1 encounters, 1 balls thrown, 1 of 1 \
       caught.: find, see rattata*, ball: caught, to party";
    case "a foe ending the battle (Whirlwind/Roar) keeps looking for another"
      (decide [ Some "rattata"; Some "rattata" ] [ Broke_free; Fled; Caught ])
      "Capture: caught 1 rattata (party): 2 encounters, 3 balls thrown, 1 of 1 \
       caught.: find, see rattata, ball: free, ball: fled, find, see rattata, \
       ball: caught, to party";
  ]

(* Whether the plan's args pass a capture that met [seen]. *)
let passes args seen throws () =
  let plan = Result.get_ok (Capture_plan.decode (obj args)) in
  let g =
    { seen = List.map encounter seen; throws; trace = []; flees = true }
  in
  let result = Capture.run (fake_game_steps g) plan ~party:2 in
  if Capture.passes plan result then "passed" else Capture.end_name result.end_

let one_of_two =
  {|{"uncaught": ["onix"], "catches": 2, "fewest": 1, "encounters": 2}|}

let passing =
  [
    case "the encounters ran out with the fewest caught"
      (passes one_of_two [ Some "onix"; Some "onix*" ] [ Caught ])
      "passed";
    case "the encounters ran out with fewer"
      (passes one_of_two [ Some "onix*"; Some "onix*" ] [])
      "out_of_encounters";
    case "no fewest: every catch is needed"
      (passes {|{"uncaught": ["onix"], "catches": 2, "encounters": 2}|}
         [ Some "onix"; Some "onix*" ]
         [ Caught ])
      "out_of_encounters";
    case "a faint fails even with the fewest caught"
      (passes one_of_two
         [ Some "onix"; Some "onix" ]
         [ Caught; Player_fainted ])
      "player_fainted";
  ]

let names =
  Frlg_text.Species_names.of_string
    "spearow SPEAROW\nnidoran-m NIDORAN\xe2\x99\x82\nmr-mime MR. MIME\n"

let opening species () = Capture_steps.opening_line names species

let reading =
  [
    case "the line a Spearow's battle opens with" (opening "spearow")
      "Wild SPEAROW appeared!";
    (* mGBA 2026-11-25, Route 3: "NIDORAN-M" never read. *)
    case "a Nidoran's: its sign, not the slug's -m" (opening "nidoran-m")
      "Wild NIDORAN\xe2\x99\x82 appeared!";
    case "a Mr. Mime's: its dot and space" (opening "mr-mime")
      "Wild MR. MIME appeared!";
    case "a slug not in the names: uppercased" (opening "pidgey")
      "Wild PIDGEY appeared!";
  ]

(* The looks a throw waits through, from the probes of real mGBA frames
   (fixtures/capture_throw.looks.jsonl, cut from the run's wire log): which show
   the player's Pokemon down. *)
let looks =
  List.map
    (fun (image, probes) -> (image, { Wire.seq = 0; t_ms = 0.; probes }))
    (Image_probe_fixtures.read_image_probes "fixtures/capture_throw.looks.jsonl")

let player_down () =
  String.concat "; "
    (List.filter_map
       (fun (image, m) ->
         if Capture_steps.player_down m then
           Some (List.nth (String.split_on_char ',' image) 1 |> String.trim)
         else None)
       looks)

(* Sweet Scent by slot 4 of a party of 4: a catch that joins the party puts it
   one place further from the last; one that goes to the PC does not. *)
let sweet_scent_places () =
  let places = ref [] in
  let g = { seen = []; throws = []; trace = []; flees = true } in
  let battle ~from_last =
    places := from_last :: !places;
    true
  in
  let steps =
    Result.get_ok
      (Capture_steps.with_sweet_scent ~battle ~slot:4 ~party:4
         (fake_game_steps g))
  in
  let find () = ignore (steps.find_encounter () : bool) in
  let catch d = ignore (steps.finish_catch d : bool) in
  find ();
  catch Party;
  find ();
  catch Party;
  find ();
  catch Pc;
  find ();
  String.concat " " (List.rev_map string_of_int !places)

let sweet_scent_past_party () =
  let g = { seen = []; throws = []; trace = []; flees = true } in
  match
    Capture_steps.with_sweet_scent
      ~battle:(fun ~from_last:_ -> true)
      ~slot:5 ~party:4 (fake_game_steps g)
  with
  | Ok _ -> "accepted"
  | Error message -> message

(* The looks that ask for the caught Pokemon's nickname. *)
let nickname_questions () =
  String.concat "; "
    (List.filter_map
       (fun (image, m) ->
         if Battle_catch_end.nickname_question m then
           Some (List.nth (String.split_on_char ',' image) 1 |> String.trim)
         else None)
       looks)

let throw_looks =
  [
    case "Sweet Scent's user, as catches join the party" sweet_scent_places
      "0 1 2 2";
    case "Sweet Scent's slot past the party" sweet_scent_past_party
      "sweet_scent_slot is 5, but the party has 4 members";
    (* The Growlithe's, a species already in the Pokedex, with both HP boxes up;
       not "Use next POKEMON?", which shows the foe's alone. *)
    case "the nickname question, for a new and a registered species"
      nickname_questions
      "the nickname question (frame 442473); the nickname question (frame \
       000281); the nickname question";
    case "both HP boxes up at the nickname question: caught"
      (fun () ->
        List.filter_map
          (fun (image, m) ->
            if String.starts_with ~prefix:"249-trade-five" image then
              Some
                (match Capture_steps.poll_throw m with
                | Some Caught -> "caught"
                | Some Broke_free -> "free"
                | Some _ -> "other"
                | None -> "-")
            else None)
          looks
        |> String.concat " ")
      "- - caught caught free";
    (* Not the catch's looks, nor a frame the player's bobbing box left. *)
    case "08-victory-road-rest testing-1: the player's Pokemon down" player_down
      "MR. MIME fainted (frame 445899); Use next POKEMON (frame 446100)";
  ]

let () =
  Table_test.run "capture"
    (decoding @ decisions @ passing @ reading @ throw_looks)
