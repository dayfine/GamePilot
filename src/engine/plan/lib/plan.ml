module type RAW = sig
  type t
end

module Make (T : Engine_rules.GAME_RULES) (Raw : RAW) = struct
  type branch = { when_ : string; then_ : event list; else_ : event list }

  and kind =
    | Talk
    | Answer of bool
    | Scene
    | Save
    | Named_action of Raw.t
    | Game of T.Action.t
    | Branch of branch

  and event = {
    id : string;
    kind : kind;
    way : string option;
    why : string;
    skip_if : string list;
    declared_after : T.Pose.t option;
    once_per_save : bool;
    time_limit_s : int option;
  }

  let rec flatten_events events =
    List.concat_map
      (fun (e : event) ->
        match e.kind with
        | Branch { then_; else_; _ } ->
            e :: (flatten_events then_ @ flatten_events else_)
        | _ -> [ e ])
      events

  let all_flags events =
    List.concat_map
      (fun (e : event) ->
        match e.kind with
        | Branch { when_; _ } -> when_ :: e.skip_if
        | _ -> e.skip_if)
      (flatten_events events)

  let pick_arm ~flag_holds { when_; then_; else_ } =
    match flag_holds when_ with
    | Some true -> then_
    | Some false -> else_
    | None -> then_ @ else_

  let rec resolve_event ~flag_holds (e : event) =
    match e.kind with
    | Branch b -> resolve_branches ~flag_holds (pick_arm ~flag_holds b)
    | _ -> [ e ]

  and resolve_branches ~flag_holds events =
    List.concat_map (resolve_event ~flag_holds) events

  type checkpoint = {
    checkpoint_id : string;
    title : string;
    start : T.Pose.t option;
    events : event list;
  }

  type repeat = {
    until : T.Postconditions.t;
    max_rounds : int;
    rounds_are_enough : bool;
  }

  type t = {
    game : string;
    checkpoint : checkpoint;
    execution : Raw.t;
    metadata : Raw.t option;
    postconditions : T.Postconditions.t option;
    retries : int;
    repeat : repeat option;
  }

  let default_retries = 3

  let make ?metadata ?postconditions ?(retries = default_retries) ?repeat ~game
      ~checkpoint ~execution () =
    { game; checkpoint; execution; metadata; postconditions; retries; repeat }

  let update ?game ?checkpoint ?execution ?metadata ?postconditions ?retries
      ?repeat t =
    {
      game = Option.value game ~default:t.game;
      checkpoint = Option.value checkpoint ~default:t.checkpoint;
      execution = Option.value execution ~default:t.execution;
      metadata = Option.value metadata ~default:t.metadata;
      postconditions = Option.value postconditions ~default:t.postconditions;
      retries = Option.value retries ~default:t.retries;
      repeat = Option.value repeat ~default:t.repeat;
    }
end
