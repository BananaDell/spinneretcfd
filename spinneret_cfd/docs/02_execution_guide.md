# Execution guide

Run these in order. Each one builds on confidence from the last — don't skip
ahead to Tier B/C before `00` and `01` are working, since they're your
evidence that the mesh, BCs, and solver architecture are all sound before any
of the more exotic physics gets layered on.

## Step 0 — generate the meshes

```bash
cd geometry
./make_all_meshes.sh
cd ..
```

Produces `spinneret_sharp.msh` (4,800 cells), `spinneret_sharp_coarse.msh`
(2,380), `spinneret_sharp_fine.msh` (7,203), and `spinneret_fillet.msh`
(4,800, rounded corner). Expect a few seconds total.

## Step 1 — case 00: Newtonian baseline

```bash
cd cases/templates/00_newtonian_baseline
./Allrun
```

This is purely a mesh/BC/solver sanity check — constant viscosity, no
shear-thinning yet (guideline execution-order step 3). What "looks right":

- `checkMesh` (printed at the top of the log) ends with `Mesh OK`, and shows
  `Wedge wedge_back/wedge_front with angle 2.5 degrees` with **no** "centre
  plane does not align" error.
- Residuals for `p`, `U`, `h` drop several orders of magnitude and SIMPLE
  reports convergence (or you hit `endTime` with residuals already tiny).
- Outlet mean velocity ≈ 0.1415 m/s (this is a pure mass-conservation
  result — true regardless of viscosity — see `docs/03_validation.md` for
  why a *naive* patch average can look wrong here and how to do it right).

## Step 2 — case 01: BirdCarreau, isothermal (the core hydraulics case)

```bash
cd ../01_birdcarreau_isothermal
./Allrun
```

Switches on the real n=0.5 shear-thinning viscosity (guideline step 4). The
`Allrun` script automatically initializes from case 00's converged field if
it finds one — that's the continuation strategy from guideline Section 7.2,
though in this project's own testing it converged fine even from a cold
start.

What "looks right": capillary wall shear rate (away from the sharp corner)
in the neighborhood of 26,000–28,000 /s; total pressure drop somewhat above
the 0.41 bar analytical estimate (real entrance/corner effects add to it —
this project's own run found ≈0.53 bar). Full comparison in
`docs/03_validation.md`.

**If this doesn't converge:** see `docs/04_troubleshooting.md`, and consider
the n-continuation ladder (guideline Section 7.2: solve n=1 fully, then 0.8,
then 0.65, then 0.5, using each as the next one's starting field).

## Step 3 — case 01b: power-law cross-check

```bash
cd ../01b_powerlaw_crosscheck
./Allrun
```

Same flow, but with the *unregularized* power law instead of BirdCarreau
(guideline Section 3.2/9 item 3). Compare shear-rate and pressure fields
against case 01 — they should agree closely everywhere except very near the
centerline (r≈0), where shear rate → 0 and only the BirdCarreau fit stays
bounded.

## Step 4 — mesh independence and fillet studies

```bash
cd ../../..
./scripts/make_mesh_study_cases.sh
cd cases/mesh_study/coarse && ./Allrun && cd ../../..
cd cases/mesh_study/fine && ./Allrun && cd ../../..
cd cases/fillet/filleted && ./Allrun && cd ../../..
```

Compare each against case 01 directly (same physics, different mesh/geometry
only). Full guidance on what to look for — including a real, somewhat
surprising finding about the **fine** mesh's non-orthogonality — is in
`docs/06_sensitivity_studies.md`.

## Step 5 — case 02: Tier A (one-way thermal)

```bash
cd cases/templates/02_tierA_oneway_thermal
./Allrun
```

Adds viscous dissipation heating with BirdCarreau still fixed at 60°C
(guideline step 8) — this tells you how hot the melt gets from shear
heating alone, before asking whether that heat feeds back into viscosity.
Expect a very small bulk temperature rise (guideline analytical estimate:
~0.02°C) — the residence time (0.35 ms) is far shorter than the radial
conduction time (6.22 ms), so there's little time for heat to do anything
dramatic. Check local hot spots near the high-shear corner too, not just
the bulk average.

## Step 6 — cases 03 and 04: two-way coupling

```bash
cd ../03_tierB_coupled_compressible && ./Allrun && cd ../../..
cd cases/templates/04_tierC_coupled_incompressible && ./Allrun && cd ../../..
```

Both solve the same physical question — does dissipation heating feed back
into viscosity in a way that matters — through two different mechanisms
(guideline Section 3.3). **Run case 04 (Tier C) first**: it's the more
thoroughly validated mechanism in this project (see
`docs/00_START_HERE.md`). Before trusting either one's coupled result, run
the validation check both `Allrun` scripts call automatically:

```bash
python3 scripts/validate_thermal_shift.py
```

This prints the hand-calculated viscosity-shift factor at several
temperatures for both mechanisms — compare against your own converged
case's `nu`/`mu` field at matching temperatures (see
`docs/03_validation.md` for exactly how, including the "fix T uniform and
kill the dissipation source" isolation trick from guideline Section 3.3).

Since this fluid's coupling effect is genuinely small (≈0.02°C bulk rise),
all three of cases 02/03/04 should agree closely on the velocity and
shear-rate fields — if Tier B or C's results look substantially different
from Tier A's, don't assume the physics is more interesting than expected;
check the coupling mechanism first.

## Step 7 — sensitivity sweeps

```bash
python3 scripts/make_sensitivity_cases.py
for d in cases/sensitivity/*/; do (cd "$d" && ./Allrun); done
```

Generates and runs the Ea (10/25/50 kJ/mol) and n (0.4/0.5/0.6) sweeps
(guideline Section 9 item 6). See `docs/06_sensitivity_studies.md` for how
to interpret the spread.

## Step 8 — post-process

See `docs/05_postprocessing.md` for ParaView recipes: shear-rate field
computation, radial/axial profile extraction, and pressure-drop
integration.
