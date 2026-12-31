# Pizza O’Clock

A Garmin Connect IQ watch face that turns the active calories you burn today into pizza
slices. It is the watch-face sibling of the
[Wanna Pizza?](https://github.com/youlsa/wannapizza) data field.

![Pizza O’Clock on a Forerunner 965](store/01-pizza-oclock.png)

## What it shows

- The date and a big clock.
- Today's slice, filling in a round arc from the tip outwards (like a pie eaten from the
  middle) as you burn active calories. Every
  288 kcal earns one slice; whole slices are counted in the orange badge.
- `1.6 slices`, then active kcal, steps and battery.

On AMOLED watches the always-on screen shows only a dim clock that moves a little every
minute (burn-in protection). Instinct-style watches put the date in the round subscreen, the slice to its left, and
the time big across the middle.

### Active calories

Garmin's daily calorie total includes resting calories (BMR). Pizza O’Clock subtracts the
resting share of the day so far, estimated from the user profile (Mifflin-St Jeor), so the
slice starts empty every morning:

```
active = calories today - BMR x (time since midnight / 24 h)
```

### Settings

| Setting | Default | Range |
|---|---|---|
| Calories per slice (kcal) | 288 | 10-5000 |
| Color theme | Classic | Classic (black), Cream, Margherita |

Themes are the `THEMES` table in `source/PizzaFaceView.mc` (background, time, accent, dim
text, badge text). Their colours are picked so they still read right on 64-colour MIP screens.
Black-and-white screens always use Classic: `resources-mono/strings` sets `Themes` to `0`,
since the 1-bit slice art is drawn for black. The always-on screen of AMOLED watches stays
black in every theme. `SHOT_THEME` forces a theme for screenshots.

## Building

You need the Connect IQ SDK (9.x) and the device files, both installed with the SDK Manager.

```sh
./build.sh                  # build for fr965 -> bin/pizzaoclock.prg
./build.sh venu3            # build for another device
./build.sh run fenix7       # build and run in the simulator
./build.sh all              # build every device in manifest.xml
./build.sh products         # list every watch-face device on Connect IQ 3.0+ in manifest.xml
CIQ_KEY=/path/to/developer_key.der ./build.sh export   # store package -> bin/pizzaoclock.iq
```

`export` refuses to run without `CIQ_KEY`: every store version must be signed with the same
key, so the key is always named explicitly.

### Supported devices

All 134 watch-face devices that run Connect IQ 3.0 or later. The 15 older ones (fenix 3,
Forerunner 230/235/630/735XT/920XT, vívoactive, vívoactive HR, epix, D2 Bravo, Approach S60,
Forerunner 45, Swim 2) are left out.

### Images

- `resources/drawables/slice*.png`, `ghost*.png`: the pizza slice in colour and as a grey
  ghost, made by `art/make_slices.py` from `art/pizza_orig.png` (the same art as Wanna Pizza?).
- `resources-mono/`: black-and-white slices for 1-bit screens (Instinct, Descent G1), made by
  `python3 art/make_mono.py resources-mono/drawables 54,70,90,116 --dark`: a white slice with
  black toppings, and the part not earned yet as a white outline. `art/make_icons.py` adds the
  folder to those devices in `monkey.jungle`.
- Time font: about 15% taller than the system number font 1.0.2 used.
  `python3 art/make_timefont.py` reads `art/time_measure.txt` (the digit height 1.0.2 drew on
  each device, measured in the simulator) and writes `resources-time/`: watches with scalable
  system fonts get their own number typeface at a larger size (`v-<face>-<size>`, used through
  `Graphics.getVectorFont`), the others a bitmap font with only 0-9 and ':' from Roboto
  Condensed Bold (`b-<height>`, `m` = 1-bit; `art/fonts/`, SIL Open Font License). Run
  `art/make_icons.py` afterwards: it adds each device's folder and its `(:vecfont)` or
  `(:bmfont)` code to `monkey.jungle`.
- Launcher icons: `python3 art/make_icons.py` draws one per device icon size into
  `resources-icon-<W>x<H>/` and rewrites the generated block in `monkey.jungle`.
- Store icons: `python3 art/make_store_icon.py store`.

## Project layout

```
manifest.xml                 app id, version, devices, permissions (UserProfile)
monkey.jungle                build configuration (per-device icon and time font folders)
build.sh                     build / export helper
source/
  PizzaFaceApp.mc            application entry point
  PizzaFaceView.mc           the watch face
resources/
  drawables/                 launcher icon, slice and ghost bitmaps
  settings/                  "Calories per slice" setting
  strings/                   app name and setting labels
resources-icon-<W>x<H>/      launcher icons for devices whose icon size is not 40x40
art/                         source art and the scripts that make the images
store/                       Connect IQ Store screenshots and icons
```

## License

[MIT](LICENSE)
