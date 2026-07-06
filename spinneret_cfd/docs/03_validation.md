# Validation: what this project's own testing found

Every number below came from an actual run in this project's validation
sandbox (OpenFOAM v1912), not from a hand-wave. Where relevant, comparisons
are made against the guideline's analytical (lubrication-theory) estimates.

## Mesh conversion and wedge validity

`checkMesh` results, after `gmshToFoam` + retyping `wedge_back`/`wedge_front`
to `wedge`:

| Mesh | Cells | Max non-orthogonality | Max skewness | Max aspect ratio | Result |
|---|---|---|---|---|---|
| sharp (base) | 4,800 | 43.99° | 0.446 | 63.6 | Mesh OK |
| coarse (-50%) | 2,380 | 11.46° | 0.446 | — | Mesh OK |
| fine (+50%) | 7,203 | **68.08°** | 0.454 | — | Mesh OK (but close to the 70° default limit) |
| fillet | 4,800 | 46.67° | **1.789** | 64.5 | Mesh OK |

Two things worth knowing, both genuine findings rather than assumptions:

1. **The fine mesh's non-orthogonality (68°) is notably worse than the base
   mesh's (44°), not better**, despite having more cells. This is a direct
   side effect of keeping the same per-segment `Progression` ratios while
   increasing the division count (as the guideline's mesh-independence
   recipe specifies): more divisions at a fixed per-segment ratio means a
   more extreme *total* stretching ratio end-to-end, and the worst of it
   shows up right at the cone/capillary block interface where two
   independently-graded transfinite blocks meet. If you build your own
   finer variant and it fails `checkMesh` outright, try softening the
   progression ratios slightly (e.g. 1.08→1.06, 1.1→1.08) rather than
   assuming something else is wrong.
2. **The fillet mesh's skewness (1.79) is markedly higher than the sharp
   mesh's (0.45)**, but still comfortably under the default 4.0 limit. This
   is the small curved feature introducing some local cell distortion —
   expected, not a red flag.

## Isothermal BirdCarreau (case 01) vs. analytical estimates

Run to convergence (3,000 SIMPLE iterations, converged directly from a cold
start — no continuation ladder was actually needed for this mesh/BC
combination, though it remains a good fallback if yours behaves
differently).

| Quantity | Analytical (guideline) | This project's CFD run | Notes |
|---|---|---|---|
| Capillary wall shear rate (fully developed, away from corner) | 28,294 /s | ≈26,400 /s | 7% apart — good agreement |
| Peak shear rate anywhere in the domain | (not estimated) | ≈39,800 /s | Located **exactly** at the cone-capillary corner (z=4.4996e-4 m, r=2.5005e-5 m) |
| Total pressure drop | ≈0.41 bar | ≈0.53 bar | +29% — see below |
| Outlet mean velocity | 0.1415 m/s | 0.1424 m/s (area-weighted) | 0.6% apart — confirms mass conservation |

**Why the CFD pressure drop is higher than the lubrication estimate**: the
analytical number comes from 1D fully-developed-flow theory applied
separately to the cone and the capillary. It can't see entrance effects,
extensional-flow contributions from the converging section, or the extra
dissipation right at the sharp corner — all of which a real 2D flow field
includes. A CFD result running ~20-30% above a simple 1D estimate for a
capillary die is normal and expected (this is essentially the same
phenomenon capillary rheometry calls the "Bagley correction" / entrance
pressure loss) — it is *not* evidence that something is wrong with the
setup. The close agreement on wall shear rate *away* from the corner (7%)
is the more diagnostic check, and it passed comfortably.

**The corner peak (≈40,000/s, 40% above the fully-developed value) sitting
exactly at the sharp re-entrant corner** is precisely the artifact the
guideline's Section 4.5 fillet-sensitivity recommendation exists to
characterize. Don't design around this single peak value without checking
it against the fillet variant first (`docs/06_sensitivity_studies.md`).

## A real pitfall: naive vs. area-weighted patch averages

Computing the outlet mean velocity two ways on case 00's converged field:

- **Unweighted mean of the 40 outlet face values**: 0.1009 m/s — looks 29%
  off from the expected 0.1415 m/s, which would be alarming if taken at
  face value.
- **Area-weighted mean** (proper): 0.1424 m/s — 0.6% off, as expected.

The mesh is radially graded (fine near the wall), so outlet faces have
noticeably different areas at different radii — a plain average over-weights
whichever radial band happens to have more faces in it, not whichever band
carries more flow. **Always area-weight patch quantities on a graded mesh.**
If you use ParaView's "Integrate Variables" filter (recommended — see
`docs/05_postprocessing.md`), it does this correctly for you automatically;
this pitfall mainly bites if you're scripting your own quick checks.

## Dictionary structures confirmed by deliberately triggering errors

Several dictionary structures in this project were determined empirically —
writing a best guess, reading OpenFOAM's own error message, and correcting —
rather than from memory alone. Documented in-line as comments in the
relevant files, but summarized here:

- `ArrheniusBirdCarreau` (case 04): coefficients split across the top level
  (`nu`, `alpha`, `Talpha`) and a nested `BirdCarreauCoeffs` sub-dict
  (`nu0`, `nuInf`, `k`, `n`) — **not** a single `ArrheniusBirdCarreauCoeffs`
  block, which is the natural first guess and fails.
- `alpha`'s dimension is `[0 0 0 -1 0 0 0]` (1/K), confirmed by OpenFOAM's
  own dimension-mismatch error when a value in K was tried first. This
  rules out the textbook reciprocal Arrhenius form and points to a form
  linear in `(T - Talpha)` instead — see `constant/transportProperties` in
  case 04 for the full derivation.
- `WLF` transport (case 03) needs `Tr` (not `Tref`), `Pr` (not `kappa`
  directly — kappa is back-derived as `Cp*mu/Pr`, same mechanism as `const`
  transport), and pairs only with `eConst`/`sensibleInternalEnergy` (not
  `hConst`/`sensibleEnthalpy`).
- `viscousDissipation` (fvOptions, both the compressible `fields (h)`/`(e)`
  and incompressible `fields (T)` forms) silently does nothing without an
  explicit `fields (...)` entry — it loads without error either way, so
  this is easy to miss.
- Compressible `divSchemes` needs explicit entries for `div(phi,U)`,
  `div(phi,h)` or `div(phi,e)`, `div(phi,K)`, `div(phi,Ekp)`, and
  `div(((rho*nuEff)*dev2(T(grad(U)))))` — `rhoSimpleFoam` will fail one
  missing-entry error at a time rather than all at once, so expect several
  rounds if you're building a compressible `fvSchemes` from scratch.

## What this project could NOT verify

See `docs/00_START_HERE.md` for the full list (`generalizedNewtonian`,
the full Tier B combination, and `energyTransport`'s actual runtime
behavior) and exactly why.
