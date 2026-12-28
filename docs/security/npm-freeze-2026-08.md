# npm dependency freeze — ChainDrop supply-chain attack (2026-08)

**Status: ended 2026-12-18.** Dependabot can open up to five npm update PRs
for `web_ui/` against `Rawhide`. CI and release builds continue to install
dependencies with `npm ci --ignore-scripts`.

## December review

The existing and updated lockfiles each contained 556 unique package versions.
Neither matched a version in the published ChainDrop indicators. All 39 changed
archives matched their lockfile SHA-512 hashes and contained no install hooks
or known ChainDrop payload filenames. The web dependency update addresses Vite,
React Router, Vitest, and compatible transitive advisories.
[Datadog ChainDrop indicators](https://securitylabs.datadoghq.com/articles/npm-worm-compromises-popular-npm-packages/#indicators-of-compromise)

## What happened

A supply-chain campaign ("ChainDrop") compromised maintainer accounts and
published malicious versions of a large number of npm packages — reported at
**868 packages across 1,381 versions**, with a wider count of 1,300+ cited the
same day. Named in early reporting: `keyv`, `cacheable`, `flat-cache`,
`file-entry-cache`.

Mechanism: a `"preinstall": "node setup.mjs"` entry added to `package.json`.
`setup.mjs` downloads the Bun runtime and runs an infostealer
(`Math_Symbol.js` / `math_init.js`) which harvests GitHub PATs and workflow
tokens (`ghp_`/`gho_`/`ghs_`), npm tokens (`npm_`), AWS/Azure/GCP credentials,
Kubernetes secrets, Vault tokens, and Stripe/Slack/Twilio keys, exfiltrating to
`npm-cache[.]com`. Stolen tokens are validated against the registry before use,
which is how the campaign spreads to the next wave of packages.

Source: https://www.bleepingcomputer.com/news/security/massive-chaindrop-npm-supply-chain-attack-infects-hundreds-of-packages/

## Our exposure: NOT AFFECTED (scanned 2026-08-05)

| Check | Result |
|---|---|
| `keyv`, `cacheable`, `flat-cache`, `file-entry-cache` in `package-lock.json` | absent at any version, direct or transitive |
| `setup.mjs` in the installed tree | none |
| `math_init.js` | none |
| `Math_Symbol.js` | one hit, **benign** — see below |
| `npm-cache[.]com` / `Shai-Hulud` strings under `node_modules` | none |
| Packages with `preinstall` / `install` / `postinstall` | **zero** |

The `Math_Symbol.js` hit is
`regenerate-unicode-properties/General_Category/Math_Symbol.js` — a 1,074-byte
Unicode data file listing the codepoints of general category `Sm`, in a package
with no lifecycle scripts. It is legitimate. The attacker's payload almost
certainly uses that name *because* it disappears into trees like ours, so the
next person to scan should expect the same hit and check the contents rather
than the filename.

A `postinstall` on `ljharb-monorepo-symlink-test` appears if you walk every
nested `package.json`; it is a test fixture inside another package and is not in
the lockfile — not installed, never executed.

**Why we were not hit:** the lockfile pins versions published before the
campaign, and none of the affected packages are in the tree at all. Note that
`npm ci` is **not** itself the protection — `npm ci` runs `preinstall`,
`install` and `postinstall` for dependencies. The pinned lockfile is.

## Initial response

1. **Dependabot npm updates frozen** — `open-pull-requests-limit: 0` for the
   `/web_ui` ecosystem. `pub` and `github-actions` are untouched.
2. **`npm ci --ignore-scripts`** in all four workflows that install web deps:
   `ci.yml`, `nightly.yml`, `release.yml`, `beta-release.yml`. Zero packages in
   the tree run install scripts today, so this is behaviour-neutral now and
   closes the vector for anything that arrives later. Verified with a clean
   `rm -rf node_modules && npm ci --ignore-scripts`: tsc clean, 34 vitest tests
   pass, `npm run build` produces a **byte-identical** bundle in
   `assets/web_app` (no diff).

## Advisories deferred in August

The August freeze deferred these advisories based on their exposure at the
time.

| Package | Severity | Note |
|---|---|---|
| `react-router` 7.12.0–8.2.0 | high | RSC-mode CSRF bypass. `web_ui` is a Vite SPA with no RSC and no server actions. Fix downgrades to 7.11.0 — breaking. |
| `brace-expansion` | high | DoS via unbounded expansion; glob paths on our own CI inputs. |
| `fast-uri` | high | Host confusion via backslash authority delimiter. |
| `postcss` ≤8.5.22 | moderate | Needs an attacker-controlled `sourceMappingURL`. |

## Verification after updates

The web bundle ships inside the desktop app. CI verifies the locked dependencies
with `npm ci --ignore-scripts`, checks the web code, and builds the bundle.

## Not done, and why

**No token rotation was performed.** Nothing in the tree could have executed the
payload, so there is no indication of theft. Rotating the **npm publish token**
is still cheap insurance given how the campaign spreads (stolen publish tokens
poison the next wave) and is the maintainer's call. GitHub PATs are not
indicated absent any other sign.
