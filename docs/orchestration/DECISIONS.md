# DECISIONS
- D-001: Kit files moved to repo root so docs/ paths in worker specs resolve. docs/api.md is the frozen contract (unchanged from kit).
- D-002 (2026-11-14): G1 hand test on real iPhone 14 Pro Max found the depth grid was read in raw sensor (landscape) orientation while display/preview is portrait: hand left/center/right in the picture hit raw bottom/middle/top rows. Fixed in DepthProvider.portraitCells (unit tested). Re-verification on device PENDING; G1 stays NOT PASS until then.
