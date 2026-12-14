open Sv_walk
module A = Sv_rules.Action

let prompt_steps (steps : Walk_and_talk.game_steps) ~name :
    Mash_until_prompt.game_steps =
  let module Input = Sv_actions.Story_input in
  {
    read_dialog = (fun () -> (steps.read_screen ()).dialog);
    press_a = (fun () -> Input.press steps.submit Wire.A);
    wait = Input.wait steps.submit;
    now = steps.now;
    failed =
      (fun kind message ->
        Engine_run.Failure.cause kind ("SV " ^ name ^ ": " ^ message));
  }

let mash_until_prompt ~name ~settle_ms ~limit_ms steps =
  Result.map
    (fun () ->
      steps.Walk_and_talk_steps.log ("SV " ^ name ^ ": a choice prompt shows."))
    (Mash_until_prompt.run (prompt_steps steps ~name) ~settle_ms ~limit_ms)

(* Each interview answer's input in the fork's checkpoint 87
   (PokemonSV_AutoStory_Segment_33.cpp): pbf_press_dpad per row, then
   pbf_mash_button(A, 1000ms); 300 ms after each press and the mash, as the
   plan's own events waited. *)
let press_wait_ms = 300
let answer_mash_ms = 1_000
let answer_mash_wait_ms = 300

let cursor_moves answer : A.t list =
  if answer = 0 then []
  else
    let button : A.button = if answer > 0 then Down else Up in
    [ Press_button { button; count = abs answer; wait_ms = press_wait_ms } ]

let answer_mash : A.t =
  Mash_button
    { button = A; duration_ms = answer_mash_ms; wait_ms = answer_mash_wait_ms }

let answer_step ~settle_ms ~limit_ms answer : A.t list =
  let prompt = A.Mash_until_prompt { settle_ms; limit_ms } in
  (prompt :: cursor_moves answer) @ [ answer_mash ]

let answer_steps ~answers ~settle_ms ~limit_ms =
  List.concat_map (answer_step ~settle_ms ~limit_ms) answers

let play ~name steps : A.t -> _ = function
  | Mash_until_prompt { settle_ms; limit_ms } ->
      mash_until_prompt ~name ~settle_ms ~limit_ms steps
  | Press_button { button; count; wait_ms } ->
      Walk_and_talk.press_button steps ~button ~count ~wait_ms
  | Mash_button { button; duration_ms; wait_ms } ->
      Walk_and_talk.mash_button steps ~button ~duration_ms ~wait_ms
  | other ->
      Error
        (Engine_run.Failure.cause ~repeats:false "dispatch"
           (A.to_string other ^ " is not an answer step"))

let answer_prompts ~name ~answers ~settle_ms ~limit_ms steps =
  List.fold_left
    (fun result step -> Result.bind result (fun () -> play ~name steps step))
    (Ok ())
    (answer_steps ~answers ~settle_ms ~limit_ms)
