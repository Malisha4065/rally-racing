// The ground rushing past close to the camera, smeared the way it travels.

uniform vec2 smear = vec2(0.0); // East and south metres that the camera travels in one exposure.

const float SMEAR_FROM = 15.0; // Metres from the eye where it starts to fade,
const float SMEAR_TO = 26.0; // and where nothing is left of it.

// How much of the smear there is at a distance from the eye, 0 to 1. It grows
// with speed, so nothing jumps when the car pulls away.
float smear_at(float eye) {
	return smoothstep(0.02, 0.20, length(smear)) * (1.0 - smoothstep(SMEAR_FROM, SMEAR_TO, eye));
}

// step_uv: the smear as a step across the texture. Each look at the texture
// covers a quarter of it, so four of them leave no gaps.
vec4 smeared(sampler2D tex, vec2 uv, vec2 step_uv, float share) {
	if (share <= 0.0) {
		return texture(tex, uv);
	}
	vec2 way = step_uv * share * 0.25;
	vec2 right = dFdx(uv);
	vec2 down = dFdy(uv);
	float reach = max(length(way), 0.00001);
	vec2 ahead = way / reach;
	vec2 aside = vec2(-ahead.y, ahead.x);
	vec2 wide = aside * max(max(abs(dot(right, aside)), abs(dot(down, aside))), reach * 0.12);
	vec2 tall = ahead * max(max(abs(dot(right, ahead)), abs(dot(down, ahead))), reach);
	return (textureGrad(tex, uv - way * 1.5, wide, tall) + textureGrad(tex, uv - way * 0.5, wide, tall)
			+ textureGrad(tex, uv + way * 0.5, wide, tall) + textureGrad(tex, uv + way * 1.5, wide, tall)) * 0.25;
}
