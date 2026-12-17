# Antepost

Line up a new photo with an old one. Pick a "before" photo from your library, see it over the live
camera (as a ghost or as edge outlines), match it, and shoot. Saved to Photos, with a drag-to-reveal
before/after view.

## Build

```sh
brew install xcodegen   # once
xcodegen                # generates Antepost.xcodeproj from project.yml
open Antepost.xcodeproj
```

Set your signing team in Xcode, plug in your iPhone, and run. The camera needs a real device.

## What it does

- Overlay any library photo on the live camera, with opacity, drag, pinch and rotate.
- Edges mode: outline version of the old photo, better for rooms where finishes changed.
- Lens matching: reads the old photo's 35mm-equivalent focal length (EXIF) and picks the
  ultra wide or main camera plus a digital zoom. Approximate: it assumes a 13mm ultra wide
  and a 24mm main lens. Adjust `base` in `CameraModel.match` for your phone.
- Roll and pitch readout (green when level) so tilt matches.

## Known gaps

- Portrait only. A landscape "before" photo shows letterboxed; pinch to scale it.
- The capture is the full 4:3 frame; the compare view crops the before photo to fill.
- No auto-align. Vision's `VNHomographicImageRegistrationRequest` is the place to start.
