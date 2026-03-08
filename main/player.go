components {
  id: "script"
  component: "/main/player.script"
}
components {
  id: "sfx_punch"
  component: "/assets/sounds/punch.sound"
}
components {
  id: "sfx_kick"
  component: "/assets/sounds/kick.sound"
}
components {
  id: "sfx_man_dead"
  component: "/assets/sounds/man-dead.sound"
}
components {
  id: "sfx_female_dead"
  component: "/assets/sounds/female-dead.sound"
}
embedded_components {
  id: "shadow"
  type: "sprite"
  data: "default_animation: \"circle\"\n"
  "material: \"/builtins/materials/sprite.material\"\n"
  "textures {\n"
  "  sampler: \"texture_sampler\"\n"
  "  texture: \"/main/game.atlas\"\n"
  "}\n"
  "size_mode: SIZE_MODE_MANUAL\n"
  "size {\n"
  "  x: 120.0\n"
  "  y: 30.0\n"
  "}\n"
  ""
  position {
    y: -180.0
    z: -0.01
  }
}
embedded_components {
  id: "sprite"
  type: "sprite"
  data: "default_animation: \"billionaire_idle\"\n"
  "material: \"/builtins/materials/sprite.material\"\n"
  "textures {\n"
  "  sampler: \"texture_sampler\"\n"
  "  texture: \"/main/game.atlas\"\n"
  "}\n"
  ""
}
embedded_components {
  id: "hp_bg"
  type: "sprite"
  data: "default_animation: \"white\"\n"
  "material: \"/builtins/materials/sprite.material\"\n"
  "textures {\n"
  "  sampler: \"texture_sampler\"\n"
  "  texture: \"/main/game.atlas\"\n"
  "}\n"
  "size_mode: SIZE_MODE_MANUAL\n"
  "size {\n"
  "  x: 300.0\n"
  "  y: 20.0\n"
  "}\n"
  ""
  position {
    y: 250.0
    z: 0.1
  }
}
embedded_components {
  id: "hp_bar"
  type: "sprite"
  data: "default_animation: \"white\"\n"
  "material: \"/builtins/materials/sprite.material\"\n"
  "textures {\n"
  "  sampler: \"texture_sampler\"\n"
  "  texture: \"/main/game.atlas\"\n"
  "}\n"
  "size_mode: SIZE_MODE_MANUAL\n"
  "size {\n"
  "  x: 300.0\n"
  "  y: 20.0\n"
  "}\n"
  ""
  position {
    y: 250.0
    z: 0.2
  }
}
