shader_type canvas_item;

render_mode unshaded;


// ============================================================
// SNOW
// ============================================================

// Overall amount of snow.
uniform float snow_density : hint_range(0.0, 2.0, 0.01) = 0.75;

// Overall falling speed.
uniform float fall_speed : hint_range(0.0, 5.0, 0.01) = 1.0;

// Negative = left.
// Positive = right.
uniform float wind : hint_range(-3.0, 3.0, 0.01) = 0.10;

// Side-to-side movement.
uniform float horizontal_drift : hint_range(0.0, 2.0, 0.01) = 0.15;


// ============================================================
// FLAKE DISTRIBUTION
// ============================================================

// Mostly tiny flakes.
// Large flakes are intentionally rare.

uniform float tiny_weight  : hint_range(0.0, 1.0, 0.01) = 0.65;
uniform float plus_weight  : hint_range(0.0, 1.0, 0.01) = 0.18;
uniform float small_weight : hint_range(0.0, 1.0, 0.01) = 0.12;
uniform float large_weight : hint_range(0.0, 1.0, 0.01) = 0.05;


// ============================================================
// VARIATION
// ============================================================

uniform float size_variation : hint_range(0.0, 0.75, 0.01) = 0.15;
uniform float speed_variation : hint_range(0.0, 0.75, 0.01) = 0.15;


// Size of ONE pixel making up the snowflake.
uniform float pixel_size : hint_range(1.0, 12.0, 1.0) = 3.0;


// Spacing between potential snowflakes.
//
// Smaller = more possible flakes.
// Larger = more spread out.
uniform float cell_size : hint_range(32.0, 128.0, 1.0) = 64.0;


// Snow color.
uniform vec4 snow_color : source_color = vec4(1.0);


// ============================================================
// RANDOM
// ============================================================

float hash21(vec2 p)
{
	p = fract(p * vec2(123.34, 456.21));

	p += dot(
		p,
		p + 45.32
	);

	return fract(p.x * p.y);
}


// ============================================================
// PIXEL
// ============================================================

float pixel_block(
	vec2 p,
	vec2 center,
	float size
)
{
	vec2 d = abs(p - center);

	if (
		d.x <= size * 0.5 &&
		d.y <= size * 0.5
	)
	{
		return 1.0;
	}

	return 0.0;
}


// ============================================================
// FLAKE 1
// TINY SQUARE
// ============================================================

float tiny_flake(
	vec2 p,
	float px
)
{
	return pixel_block(
		p,
		vec2(0.0),
		px
	);
}


// ============================================================
// FLAKE 2
// PLUS
//
//     #
//   # # #
//     #
// ============================================================

float plus_flake(
	vec2 p,
	float px
)
{
	float f = 0.0;

	f = max(
		f,
		pixel_block(p, vec2(0.0, 0.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(0.0, -1.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(0.0, 1.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(-1.0, 0.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(1.0, 0.0) * px, px)
	);

	return f;
}


// ============================================================
// FLAKE 3
// SMALL DIAMOND
//
//   #   #
//     #
//   #   #
// ============================================================

float small_flake(
	vec2 p,
	float px
)
{
	float f = 0.0;

	f = max(
		f,
		pixel_block(p, vec2(0.0, 0.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(-1.0, -1.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(1.0, -1.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(-1.0, 1.0) * px, px)
	);

	f = max(
		f,
		pixel_block(p, vec2(1.0, 1.0) * px, px)
	);

	return f;
}


// ============================================================
// FLAKE 4
// LARGE DETAILED FLAKE
//
// Based on the top-left shape from your image.
// ============================================================

float large_flake(
	vec2 p,
	float px
)
{
	float f = 0.0;


	// CENTER

	f = max(
		f,
		pixel_block(p, vec2(0.0, 0.0) * px, px)
	);


	// VERTICAL

	f = max(f, pixel_block(p, vec2(0.0, -1.0) * px, px));
	f = max(f, pixel_block(p, vec2(0.0, -2.0) * px, px));
	f = max(f, pixel_block(p, vec2(0.0, -3.0) * px, px));

	f = max(f, pixel_block(p, vec2(0.0, 1.0) * px, px));
	f = max(f, pixel_block(p, vec2(0.0, 2.0) * px, px));
	f = max(f, pixel_block(p, vec2(0.0, 3.0) * px, px));


	// HORIZONTAL

	f = max(f, pixel_block(p, vec2(-1.0, 0.0) * px, px));
	f = max(f, pixel_block(p, vec2(-2.0, 0.0) * px, px));
	f = max(f, pixel_block(p, vec2(-3.0, 0.0) * px, px));

	f = max(f, pixel_block(p, vec2(1.0, 0.0) * px, px));
	f = max(f, pixel_block(p, vec2(2.0, 0.0) * px, px));
	f = max(f, pixel_block(p, vec2(3.0, 0.0) * px, px));


	// DIAGONAL INNER PIXELS

	f = max(f, pixel_block(p, vec2(-1.0, -1.0) * px, px));
	f = max(f, pixel_block(p, vec2(1.0, -1.0) * px, px));

	f = max(f, pixel_block(p, vec2(-1.0, 1.0) * px, px));
	f = max(f, pixel_block(p, vec2(1.0, 1.0) * px, px));


	// TOP BRANCHES

	f = max(f, pixel_block(p, vec2(-1.0, -3.0) * px, px));
	f = max(f, pixel_block(p, vec2(1.0, -3.0) * px, px));


	// BOTTOM BRANCHES

	f = max(f, pixel_block(p, vec2(-1.0, 3.0) * px, px));
	f = max(f, pixel_block(p, vec2(1.0, 3.0) * px, px));


	// LEFT BRANCHES

	f = max(f, pixel_block(p, vec2(-3.0, -1.0) * px, px));
	f = max(f, pixel_block(p, vec2(-3.0, 1.0) * px, px));


	// RIGHT BRANCHES

	f = max(f, pixel_block(p, vec2(3.0, -1.0) * px, px));
	f = max(f, pixel_block(p, vec2(3.0, 1.0) * px, px));


	return f;
}


// ============================================================
// SELECT RANDOM FLAKE
// ============================================================

float draw_flake(
	vec2 p,
	float px,
	float random_value
)
{
	float total =
		tiny_weight +
		plus_weight +
		small_weight +
		large_weight;


	if (total <= 0.0)
	{
		return 0.0;
	}


	float r =
		random_value *
		total;


	// TINY
	if (r < tiny_weight)
	{
		return tiny_flake(
			p,
			px
		);
	}


	r -= tiny_weight;


	// PLUS
	if (r < plus_weight)
	{
		return plus_flake(
			p,
			px
		);
	}


	r -= plus_weight;


	// SMALL
	if (r < small_weight)
	{
		return small_flake(
			p,
			px
		);
	}


	// LARGE
	return large_flake(
		p,
		px
	);
}


// ============================================================
// MAIN
// ============================================================

void fragment()
{
	vec2 screen_size =
		1.0 /
		SCREEN_PIXEL_SIZE;


	vec2 frag =
		UV *
		screen_size;


	// ========================================================
	// MOVE THE WORLD / GRID
	//
	// This is the important fix.
	//
	// Instead of creating a stationary cell and then moving
	// its flake away from it, we move the coordinate system.
	//
	// Therefore the flake ALWAYS remains inside the cell that
	// is currently being evaluated.
	// ========================================================

	float base_fall_speed =
		45.0 *
		fall_speed;


	vec2 movement =
		vec2(
			TIME * wind * 20.0,
			TIME * base_fall_speed
		);


	// Move backwards through the snow field.
	vec2 snow_space =
		frag -
		movement;


	// Find the CURRENT snow cell.
	vec2 current_cell =
		floor(
			snow_space /
			cell_size
		);


	float final_flake =
		0.0;


	// ========================================================
	// CHECK NEIGHBOR CELLS
	//
	// Required because larger flakes can extend outside their
	// own cell.
	// ========================================================

	// Farthest a flake's pixels can be from its cell: half the biggest flake
	// (7 blocks wide) plus its drift. Most screen pixels are out of reach of
	// the neighbor cells, so skipping those saves most of the work.
	float biggest_flake = 3.5 * pixel_size * (1.0 + size_variation);
	vec2 reach = vec2(
		biggest_flake + horizontal_drift * 12.0,
		biggest_flake + speed_variation * 10.0
	) + 0.5;
	vec2 in_cell = snow_space - current_cell * cell_size;
	int first_x = in_cell.x < reach.x ? -1 : 0;
	int last_x = in_cell.x > cell_size - reach.x ? 1 : 0;
	int first_y = in_cell.y < reach.y ? -1 : 0;
	int last_y = in_cell.y > cell_size - reach.y ? 1 : 0;

	for (int x = first_x; x <= last_x; x++)
	{
		for (int y = first_y; y <= last_y; y++)
		{
			vec2 id =
				current_cell +
				vec2(
					float(x),
					float(y)
				);


			// ------------------------------------------------
			// RANDOM DATA FOR THIS FLAKE
			// ------------------------------------------------

			float seed =
				hash21(
					id +
					vec2(4.13, 9.71)
				);


			float spawn_random =
				hash21(
					id +
					vec2(17.17, 31.91)
				);


			// ------------------------------------------------
			// DENSITY
			// ------------------------------------------------

			float spawn_probability =
				clamp(
					snow_density * 0.65,
					0.0,
					1.0
				);


			if (
				spawn_random >
				spawn_probability
			)
			{
				continue;
			}


			float position_x =
				hash21(
					id +
					vec2(51.7, 11.3)
				);


			float position_y =
				hash21(
					id +
					vec2(72.1, 43.9)
				);


			// Too far from this flake to touch it: skip the rest.
			vec2 to_flake = abs(snow_space - (id + vec2(position_x, position_y)) * cell_size);
			if (to_flake.x > reach.x || to_flake.y > reach.y)
			{
				continue;
			}


			float type_random =
				hash21(
					id +
					vec2(91.7, 42.3)
				);


			float size_random =
				hash21(
					id +
					vec2(57.2, 88.1)
				);


			float speed_random =
				hash21(
					id +
					vec2(73.9, 11.4)
				);


			float sway_random =
				hash21(
					id +
					vec2(23.8, 67.4)
				);


			// ------------------------------------------------
			// SIZE
			// ------------------------------------------------

			float size_multiplier =
				mix(
					1.0 - size_variation,
					1.0 + size_variation,
					size_random
				);


			float px =
				pixel_size *
				size_multiplier;


			// ------------------------------------------------
			// INDIVIDUAL SPEED VARIATION
			//
			// This stays SMALL intentionally.
			//
			// Large independent movement would cause the old
			// disappearing problem again.
			// ------------------------------------------------

			float speed_offset =
				(
					speed_random -
					0.5
				)
				*
				speed_variation
				*
				20.0;


			// ------------------------------------------------
			// CELL POSITION
			// ------------------------------------------------

			vec2 flake_position =
				id *
				cell_size;


			flake_position +=
				vec2(
					position_x,
					position_y
				)
				*
				cell_size;


			// ------------------------------------------------
			// SMALL LOCAL VERTICAL VARIATION
			//
			// Oscillates rather than permanently escaping
			// from its cell.
			// ------------------------------------------------

			flake_position.y +=
				sin(
					TIME *
					0.7 +
					seed *
					20.0
				)
				*
				speed_offset;


			// ------------------------------------------------
			// SIDE-TO-SIDE DRIFT
			// ------------------------------------------------

			float sway =
				sin(
					TIME *
					(
						0.7 +
						sway_random *
						0.8
					)
					+
					seed *
					30.0
				)
				*
				horizontal_drift
				*
				12.0;


			flake_position.x +=
				sway;


			// ------------------------------------------------
			// LOCAL POSITION
			//
			// IMPORTANT:
			// Compare against snow_space, NOT frag.
			// ------------------------------------------------

			vec2 local =
				snow_space -
				flake_position;


			// ------------------------------------------------
			// DRAW FLAKE
			// ------------------------------------------------

			float flake =
				draw_flake(
					local,
					px,
					type_random
				);


			final_flake =
				max(
					final_flake,
					flake
				);
		}
	}


	// ========================================================
	// OUTPUT
	// ========================================================

	COLOR =
		vec4(
			snow_color.rgb,
			snow_color.a *
			final_flake
		);
}