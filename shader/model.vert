// Vertex shader for the Model class (DS-style 3D buildings).
//
// World space: X = east, Y = up, Z = south (towards the camera).
// The camera sits at (0, camH, g0) and looks north with a downward pitch.
// This is exactly the same projection used by the Ruby ground renderer,
// so models line up perfectly with the perspective floor.
//
// Output is written directly in homogeneous clip space (no divisions),
// so hardware clipping and perspective-correct interpolation work.

uniform vec4 camA;    // sin(pitch), cos(pitch), focal length (px), camera height
uniform vec4 camB;    // g0, screen center x, screen center y, unused
uniform vec4 tgt;     // target origin on screen (ox, oy), target size (w, h)
uniform vec4 modelA;  // model origin in world: x, y (up), z (south); scale
uniform vec2 yaw;     // sin, cos of the model rotation around the up axis
uniform vec2 camYaw;  // sin, cos of the CAMERA rotation around the focus point (0, 1 = none)
uniform vec4 uvXf;    // per-material UV transform: offset u, offset v, scale u, scale v
uniform vec4 reflA;   // water reflection draw: x = 1 on, y = vertical shift (px), z = water plane height (world y)

attribute vec3 position;
attribute vec2 texCoord;

varying vec2 v_texCoord;
varying vec3 v_world;   // position AFTER the camera yaw (the space of a Ruby-rotated model): the lights are given in this space
varying vec3 v_mirror;  // reflection draw: where the mirrored vertex is drawn (the fragment shader finds the water point behind it)

const float NEAR = 16.0;
const float FAR  = 16384.0;

void main()
{
	vec3 p = position * modelA.w;

	// Reflection: the billboard is turned 180 degrees around its own horizontal axis (same plane, image upside down below
	// the feet), which on screen is the vertical flip of the character. A true world mirror of a camera-facing billboard
	// would be seen edge-on.
	bool reflection = reflA.x > 0.5;
	if (reflection)
	{
		p.y = -p.y;
		p.z = -p.z;
	}

	vec3 w;
	w.x =  p.x * yaw.y + p.z * yaw.x;
	w.y =  p.y;
	w.z = -p.x * yaw.x + p.z * yaw.y;
	w += modelA.xyz;
	if (reflection)
		w.y += reflA.y;
	// Camera yaw: rotate the world offset (relative to the focus point) into
	// camera space. Same matrix as the model yaw above and as the Ruby
	// DSOverworld::Camera#rotate, so a caller can either pre-rotate the
	// position in Ruby (camYaw = 0, 1) or hand the raw offset to the shader.
	float rx =  w.x * camYaw.y + w.z * camYaw.x;
	float rz = -w.x * camYaw.x + w.z * camYaw.y;
	w.x = rx;
	w.z = rz;
	v_world = w;   // same space whether the yaw was applied in Ruby (camYaw = 0,1) or here: one light position fits every draw
	v_mirror = w;
	if (reflection)
		v_world.y = 2.0 * modelA.y - (w.y - reflA.y);   // lit like the character above the water

	float sinP = camA.x;
	float cosP = camA.y;
	float focal = camA.z;

	vec3 rel = vec3(w.x, w.y - camA.w, w.z - camB.x);

	float depth = -sinP * rel.y - cosP * rel.z;   // distance along the view axis
	float up    =  cosP * rel.y - sinP * rel.z;   // component along camera "up"

	float cx = (2.0 / tgt.z) * (focal * rel.x + (camB.y - tgt.x) * depth) - depth;
	float cy = (2.0 / tgt.w) * (-focal * up   + (camB.z - tgt.y) * depth) - depth;

	float A = (FAR + NEAR) / (FAR - NEAR);
	float B = -2.0 * FAR * NEAR / (FAR - NEAR);
	float cz = A * depth + B;

	// Reflection: same position on screen, but the DEPTH of the point of the water plane seen through it (t = how far along
	// the view ray the plane is). The reflection then sits on the water: land, banks and lily pads in front of it hide it.
	if (reflection)
		cz = A * depth + B * max(camA.w - w.y, 1.0) / max(camA.w - reflA.z, 1.0);

	gl_Position = vec4(cx, cy, cz, depth);

	v_texCoord = texCoord * uvXf.zw + uvXf.xy;
}
