shader_type canvas_item;

// VFX pass 2: cheap 2-tone pixel shading + subtle rim highlight for the
// 16x16 actor sprites. Keeps the damage-flash `overlay`/`blend` behaviour of
// color_flash.gdshader (the ColorFlash AnimationPlayer drives `blend`).
//
// The sprite is sampled at its native pixel grid (hframes=8 strip, 16x16
// frames): UVs are snapped to the frame's pixel grid so the shading is
// per-pixel and stays crisp under the 2x camera zoom.

uniform vec3 overlay:source_color = vec3(1.0);
uniform float blend:hint_range(0.0, 1.0);

// Shading knobs (defaults tuned for the purple arena palette).
uniform float shade_amount:hint_range(0.0, 1.0) = 0.16;   // bottom-half darkening
uniform float rim_amount:hint_range(0.0, 1.0) = 0.22;     // top-edge rim lift
uniform vec4 rim_color:source_color = vec4(0.85, 0.82, 1.0, 1.0);

void fragment(){
	vec4 tex = texture(TEXTURE, UV);
	vec3 col = tex.rgb;
	if (tex.a > 0.01) {
		// Snap to the native pixel grid (works for any strip width:
		// strip6/7/8 all use 16px-tall frames).
		vec2 pix = floor(UV / TEXTURE_PIXEL_SIZE);
		// Bottom-half darkening (2-tone): lower rows read as shadow side.
		float lower = step(9.0, pix.y);
		col *= mix(1.0, 1.0 - shade_amount, lower);
		// Rim highlight: a pixel is on the rim when it is opaque and the
		// pixel directly above it is transparent (top silhouette edge).
		vec4 up = texture(TEXTURE, (pix + vec2(0.0, -1.0)) * TEXTURE_PIXEL_SIZE);
		float rim = step(0.01, tex.a) * (1.0 - step(0.01, up.a));
		col = mix(col, rim_color.rgb, rim * rim_amount);
	}
	COLOR.rgb = mix(col, overlay, blend);
	// COLOR.a is left untouched: the sprite's modulate alpha (player
	// invulnerability blink animates Sprite2D:modulate alpha) is still
	// multiplied with the texture alpha by the renderer.
}