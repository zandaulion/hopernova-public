// Where a line of sight passes a planet. The globe is a ball seen in perspective, so off the
// middle of the screen its outline is larger than, and shifted from, a circle drawn round its
// centre. Everything that hugs a planet measures from the line of sight instead, and then
// fits the globe anywhere on the screen.

varying vec3 rel_pos;      // this point, from the planet's centre (world axes)
varying flat vec3 rel_cam; // the camera, from the planet's centre

// The point of this fragment's line of sight nearest to the planet's centre: its length is
// under the planet's radius exactly where the globe covers the screen.
vec3 nearest_to_centre() {
	vec3 d = normalize(rel_pos - rel_cam);
	return rel_cam - d * dot(rel_cam, d);
}
