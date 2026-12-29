# Oxygen visual verification

Actual production-widget and browser images from the pinned
[Update Goldens workflow 52438517516](https://github.com/linux4life1/front-porch-AI/actions/runs/52438517516)
at source `7ba0c1088c6a433bf58f8889354d1bd3392b4f39`, rooted at
Rawhide `47b54495ad3a33eab4e554a3ab273cdbabc016a5`. Both jobs passed.
Native images are actual seeded production-widget fixtures, not an
installed desktop window. Web images are unmasked Chromium real-app
captures at wide and phone viewport sizes, distinct from masked baselines.
Porch before and Oxygen after use the same synthetic fixture. Both
native and browser show the integrated Search chats control. No mockups.
The new native test also checks the actual canvas gradient stops and flat
background against every scene daypart/weather/temperature peak, including
thick fog and clouds.

See [historical design references](../../design/oxygen-theme-reference.md).
