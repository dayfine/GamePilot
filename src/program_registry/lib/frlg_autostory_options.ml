(* Options and program descriptor for frlg.autostory. *)

let starter_option : Run_options.declared =
  {
    key = "starter";
    value = Run_options.One_of [ "bulbasaur"; "charmander"; "squirtle" ];
    presence = Run_options.Default "squirtle";
    doc = "starter picked from Oak's table (squirtle is the default)";
  }

let use_mail_glitch_option : Run_options.declared =
  {
    key = "use_mail_glitch";
    value = Run_options.One_of [ "true"; "false" ];
    presence = Run_options.Optional;
    doc =
      "use Mail Glitch + Lv 100 Lapras carry after Safari Zone (default false \
       for squirtle, true for charmander and bulbasaur)";
  }

let program
    (make :
      id:string ->
      name:string ->
      category:Descriptor.category ->
      description:string ->
      dir:string ->
      backends:Descriptor.backend list ->
      ?options:Run_options.declared list ->
      unit ->
      Descriptor.t) ~fly_slot =
  make ~id:"frlg.autostory" ~name:"AutoStory" ~category:Descriptor.Story
    ~description:"Plays the story from a new game to Lavender Town."
    ~dir:"autostory" ~backends:[ Descriptor.Mgba ]
    ~options:[ starter_option; use_mail_glitch_option; fly_slot ]
    ()
