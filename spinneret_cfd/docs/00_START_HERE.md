# Start here: what was actually verified

This project was built by actually installing OpenFOAM and Gmsh and running
things, not just writing dictionaries from memory. That's valuable, but it
comes with an important asterisk: the sandbox used for verification runs
**OpenFOAM v1912** (December 2019, ESI/OpenCFD lineage), not the **v2312**
(December 2023) this whole project is written for. Four years and several
major releases separate them. Most of what's below carried over perfectly.
One real, load-bearing feature did not exist yet in v1912. Here's the exact
breakdown, so you know where to spend your own verification effort first.

## Fully verified, end to end, in this exact form

- **Mesh conversion.** `gmshToFoam` on your exact `.msh`, retyping
  `wedge_back`/`wedge_front` from `patch` to `wedge`, then `checkMesh` — run
  on all four geometry variants (sharp/coarse/fine/fillet). All pass with
  `Mesh OK`, correct wedge angles, and no stray `defaultFaces`. This is the
  single most common failure point for a Gmsh-built axisymmetric wedge, and
  it's solid.
- **The fillet geometry.** Derived from scratch (tangent-circle geometry,
  not a built-in Gmsh fillet command, since the base file uses Gmsh's
  built-in kernel rather than OpenCASCADE), then actually meshed and
  checked. Worked on the first real attempt after the derivation — see
  `docs/03_validation.md` for the numbers.
- **`ArrheniusBirdCarreau` viscosity model** (case `04_tierC...`'s core
  mechanism): the exact dictionary structure — `alpha`/`Talpha`/`nu` at the
  top level of `transportProperties`, `nu0`/`nuInf`/`k`/`n` nested under
  `BirdCarreauCoeffs` (**not** `ArrheniusBirdCarreauCoeffs`) — was found by
  deliberately triggering OpenFOAM's own error messages and iterating, then
  run to full convergence (3000 SIMPLE iterations, isothermal) and
  cross-checked against the guideline's analytical estimates. See
  `docs/03_validation.md` for how close it came.
- **`rhoSimpleFoam` + `rhoConst` + `const` transport** (case
  `00_newtonian_baseline`'s mechanism): built, ran, converged, and its
  outlet velocity matches mass conservation to within 0.6% once properly
  area-weighted (a real pitfall — see the note in
  `docs/03_validation.md`/`docs/04_troubleshooting.md` about naive patch
  averages on a graded mesh).
- **`rhoSimpleFoam` + `rhoConst` + `WLF` transport** (case
  `03_tierB...`'s thermal mechanism, on its own, without
  `generalizedNewtonian` active): built and run to convergence.
- **`viscousDissipation` fvOption** requires an explicit `fields (...)`
  entry — confirmed by trial (it silently does nothing without it).

## Not independently verified — built from documentation + guideline, not from a passing test in this sandbox

- **`generalizedNewtonian`** (cases `01`, `01b`, `02`, `03`'s core shear-thinning
  mechanism, via `constant/turbulenceProperties`). This is a genuinely
  real, official OpenFOAM feature — introduced in the v2012 release
  (confirmed against OpenFOAM's own release notes) — but it **does not
  exist in v1912 at all**. Deliberately testing this in the sandbox
  confirms it precisely: v1912's compiled `laminarModel` types are only
  `(Maxwell Stokes)`, full stop. This isn't a syntax quirk to route around;
  the feature is simply absent two years before this version. So the
  syntax in these four cases' `turbulenceProperties` files is correct per
  OpenFOAM's documentation and the guideline, but it's the one major piece
  in this whole project that a passing test in this sandbox can't back up.
  **This is the first thing to sanity-check in your real v2312
  environment** — run case `00`, then case `01`, and confirm you get past
  the point where v1912 fails (`Unknown laminarModel type`).
- **The full Tier B combination** (`generalizedNewtonian` BirdCarreau shape
  *together with* WLF's T-dependence) — each half was tested separately
  (see above), but not the combination, for the same v1912-vs-v2312 reason.
- **`energyTransport` function object** (case `04`'s two-way coupling
  mechanism). This one hits an actual bug in the v1912 sandbox — a
  `"error in IOstream 'sha1'"` fatal error the instant the time loop
  starts. This is a documented, general, compiler/build-related
  function-object bug (see OpenFOAM-9 issue tracker discussions), not
  something specific to this project's dictionaries, and it was not fixed
  by any dictionary-level change tried here (including
  `runTimeModifiable false`, despite an earlier draft of this project
  incorrectly claiming that fixed it — it doesn't). If your v2312 install
  hits the same error, that's very likely this same known issue rather
  than a mistake in the case; Tier B (case `03`) reaches the same
  two-way-coupled physics through the native compressible energy equation
  instead, with no dependence on this function object at all.
- **The `alpha` dimension is confirmed** (`[0 0 0 -1 0 0 0]`, i.e. 1/K —
  OpenFOAM's own dimension-checking rejected a value given in K), and
  dimensional analysis from that fact alone rules out the textbook
  reciprocal Arrhenius form. But the actual numeric *shift behavior*
  (does raising T by 20 K really cut viscosity by the expected factor?)
  couldn't be observed end-to-end, because that requires a live T field
  from `energyTransport`, which hits the bug above. `scripts/
  validate_thermal_shift.py` gives you the hand-calculated numbers to
  check your own run against.
- **Tier B's `polynomial`/`tabulated` transport, as the guideline
  originally specified them, do not exist as registered combinations with
  `rhoConst`** in this OpenFOAM build — confirmed by deliberately
  triggering OpenFOAM's "Unknown fluidThermo type" error and reading
  through the ~170 combinations it lists. `rhoConst` only pairs with
  `const` or `WLF`. This project uses `WLF` instead (arguably a better
  physical fit anyway — see case `03`'s `thermophysicalProperties` for the
  full reasoning). **Worth re-checking in v2312** in case this was added
  since v1912 — a one-line way to check is in
  `docs/04_troubleshooting.md`.

## Why this matters practically

None of the above should stop you from running this project — every piece
is either verified directly, or is standard, documented OpenFOAM syntax with
a clear, specific note about exactly what wasn't confirmed and how to check
it yourself. But it does mean the order in `docs/02_execution_guide.md`
(verified mechanisms first) is worth following rather than jumping straight
to Tier B or C — if something doesn't work, you'll already know from case
`00` and `01` whether it's your environment or the case files.
