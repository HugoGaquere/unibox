# Pip artboards

Open [screens.html](screens.html) locally to see the final inbox. Append `?light/group` or `?dark/chat` to switch boards. Use the folder and filename of any exported board without its .png extension. Each canvas is 402 × 874 pt at 2×. These are static states with invented data.

Edit [screens.js](screens.js) for screen composition and [screens.css](screens.css) for layout and colour. The final screens also use the shared primitives in [studies.js](studies.js) and [studies.css](studies.css). The original Pip bird is drawn in [pip.svg](../../icon/pip.svg). The system supplies its corner mask.

With Playwright for Python and its bundled Chromium installed, run the following from this directory. The full export also renders the opaque 1024 px icon. Rendering needs no network access.

```sh
python3 export.py
python3 export.py light/inbox dark/chat
```

The export prints content bounds, the top of any bottom controls and potential horizontal overflow for visual checks.

## Feature flows

Open [flows.html](flows.html) with the board name as the query, for example `?mentioned-dark`. Edit [flows.js](flows.js) and [flows.css](flows.css). Run `python3 flows.py` for all 402 × 874 pt flow boards at 1× or pass names separated by spaces. The script checks rendering errors, content bounds and safe areas. Uppercase captions show mutually exclusive component variants for review. The [atlas](../../FEATURES.md) explains where to use them.

[glass.css](glass.css) supplies the shared optical treatment for core and flow screens. [keyboard.js](keyboard.js) and [keyboard.css](keyboard.css) add the ten paired composer states. Run `python3 flows.py keyboard-reply keyboard-reply-dark` to render one pair. The static keyboard and diffusion illustrate placement and overlap only. Use the [native APIs](../../GLASS.md) and check the actual system keyboard, scroll edges and accessibility settings on device.

## Direction studies

Open [directions.html](directions.html) locally. Append `?a-inbox`, `?a-chat`, `?b-inbox` or `?b-chat` to the URL to switch artboards. Each is 402 × 874 pt. To reproduce the 3× PNGs, run `python3 render.py` in this directory with Playwright for Python and its bundled Chromium installed. No network connection is needed to render.

Edit sample conversations and original line drawings in [studies.js](studies.js) and styling in [studies.css](studies.css). The status area, controls, symbols and materials are approximations for review. On device use system chrome, SF Symbols and system text styles. No Apple font or symbol assets are embedded. The render uses [Inter](https://rsms.me/inter/) Latin variable from @fontsource-variable/inter 6.0.3 under the [SIL Open Font License](files/Inter-LICENSE.txt). Network labels are set in plain type.

## Sample photography

[contacts.png](contacts.png) is a fictional contact sheet created with the built-in OpenAI image generator. The screens crop individual tiles in CSS. The artwork and example conversations are for the mockups only.

### Generation prompt

Create a single square photographic contact sheet for fictitious chat UI test data. EXACTLY 3 by 3 equal square photographs edge to edge, NO GAPS, no borders, typography, logos or graphic elements. Photorealistic personal phone photos of fictional adults and scenery. Variety and a lot of personality. Each individual face centered within its own square, candid framing, nice natural light, warm colors, read well cropped as tiny round avatars.

Top left: laughing 28-year-old woman with dark wavy brown hair and bangs wearing a cream sweater looking to the side against a pale warm sky, side sunlight, face close up.

Top middle: alpine lake, peaks and pine trees in warm evening light, rich blues, outdoors group profile picture.

Top right: attractive young adult man with dark brown skin and a close crop haircut, round dark glasses, white shirt, vivid ochre wall behind him.

Middle left: Asian woman age 31 black bob, dark blue jacket, red scarf, smiling on city street.

Middle middle: ginger tabby cat sleeping in a sunbeam, close up.

Middle right: adult man with mustache, short curls, teal t-shirt, outside in a garden.

Bottom left: sunny yellow and white daisies against blue sky.

Bottom center: short haired woman with freckles and sunglasses, red hair, green hills.

Bottom right: a young man in an orange beanie by the sea, candid.
