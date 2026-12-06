// Things that give their own light (lantern panes, shrine crystals, embers): their colour, untouched by sun or shade.
shader_type spatial;
render_mode unshaded;
void fragment() { ALBEDO = COLOR.rgb; }
