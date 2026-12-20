# Production notes

A blank photorealistic iPad device shell was generated using the built-in ImageGen tool (not the CLI/API fallback). The device display was then filled with unchanged native screenshot pixels using deterministic composition. Text and simple background/glass geometry were rendered separately to preserve exact English copy and actual application UI. Typography: installed Manrope ExtraBold, Bold and Regular; the original font source was unavailable, so exact file identity is unverified.

## Final device-shell prompt

Use case: product-mockup. Generate one isolated photorealistic Apple iPad Pro 13-inch M5 in PORTRAIT orientation, perfectly straight on front view, absolutely no perspective or rotation. Black titanium very thin edge, realistic subtle metallic reflections along the outer rim, uniform narrow black bezel, authentic rounded rectangle device body. Screen aspect ratio exactly 3:4, device body's width:height about 0.768. The screen must be perfectly blank solid flat pure #121025 without text, logos, icons, UI or any reflection, to allow later insertion of a REAL app screenshot. Camera is a tiny realistic dark circle at the midpoint of the right-hand bezel in portrait orientation. Object should occupy almost entire canvas, fully visible including bottom corners and thin power/volume buttons on exterior edges. Transparent background everywhere outside the tablet, no shadow outside object, no glow, no decor, no stand, no hands. High resolution crisp front-view product mockup suitable for matching a premium dark purple app advertising series. Do not generate any UI, text or logos whatsoever. Only ONE tablet.

## Checks

PASS: exact PNG IHDR dimensions 2064 × 2752; RGB color type 2; 8-bit; no alpha channel or transparency key; sRGB profile; native screenshot pixel equality in sampled unobscured regions; independent visual review of all four reference/final pairs; original project Git status unchanged before new marketing files.

Required copy checked visually against the user's brief. Optional Apple Vision OCR could not run in the current restricted environment; no OCR pass is claimed.
