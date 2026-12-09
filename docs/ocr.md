# On-device sign reading

`ios/HeadsUp/OCR/SignReader.swift` recognizes text from a caller-supplied frozen
`CVPixelBuffer` using Apple's Vision `VNRecognizeTextRequest`. Recognition is
on-device and does not use the network or save the image. The caller owns the
snapshot lifetime and supplies its `UIInterfaceOrientation`.

`SignReader.read(pixelBuffer:orientation:minimumConfidence:)` returns `.found`,
`.none`, or `.unavailable`. It uppercases and trims accepted lines, with a default
confidence threshold of 0.5. `SignMatcher` flags the whole token `EXIT`, or `ROOM`
and `RM` followed by a numeric token of at most five digits. Other text remains
ordinary recognized text. `SignSpeechFormatter` speaks at most two distinct items;
empty or unavailable recognition says “I couldn't read any text.” It does not
describe an exit's usability or give directional assurances.

Recognition boxes use Vision's normalized lower-left coordinate convention.
Bearing is omitted because a pixel buffer and orientation alone do not supply
camera intrinsics. A future caller with intrinsics can use the convention in
`QueryGeometry.swift` to calculate bearing from the box center.

## Target registration

Register these new files in Xcode (the project file is intentionally not changed):

- App target **HeadsUp**: `ios/HeadsUp/OCR/SignReader.swift`
- Test target **HeadsUpTests**: `ios/HeadsUpTests/OCR/SignReaderTests.swift`

The tests render SIMULATED high-contrast EXIT, ROOM 204, STAIRS, blank, and low-
contrast EXIT fixtures with Core Graphics/Core Text. Vision-dependent fixture tests
skip when Vision reports unavailable. Low-contrast output is recorded as an
observation because it may vary across OS and Vision versions. These fixtures do
not verify a camera, real signs, or recognition in the real environment. Real-camera
sign reading is **NOT VERIFIED**.
