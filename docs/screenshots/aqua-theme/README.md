# Aqua visual verification

Actual production-widget and browser images from the pinned
[Update Goldens workflow 52409388847](https://github.com/linux4life1/front-porch-AI/actions/runs/52409388847)
at source commit `2dc159c76bfbac606acc6ced39072b00c55cac3b`, on merged
Rawhide `26414629e809d1458f62be715d01407760df972a` (includes archive search,
conversation management, and Aero). Both render jobs passed. Native images show
actual Flutter production-widget fixtures with seeded characters, not an
installed desktop window. Web images are unmasked Chromium screenshots of the
real host app at wide and phone sizes, distinct from masked test baselines. No
mockups. Porch before and Aqua after images use the same fixtures. Integrated
library images include Search chats; chat and folder dialog demonstrate actual
controls and contrast, with the same theme tokens in both clients.

See [historical reference note](../../design/aqua-theme-reference.md) for the
Cheetah/Jaguar/Panther source screenshots and original design choices.
