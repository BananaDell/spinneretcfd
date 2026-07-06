# Sensitivity studies: how to interpret them

## Mesh independence (`cases/mesh_study/coarse`, `fine`)

Compare against `cases/templates/01_birdcarreau_isothermal` (the reference
resolution) on:
- Capillary wall shear rate (fully-developed region)
- Total pressure drop
- The corner peak shear-rate value specifically

If coarse/base/fine agree closely on the first two but the **corner peak
keeps climbing** with refinement, that's expected and important: a sharp
geometric corner is a mild stress/shear-rate singularity, and CFD values
right at it are somewhat mesh-dependent by nature (they don't fully
converge under refinement the way a smooth-flow quantity does). This is
exactly why the fillet variant exists — compare the fillet case's peak
shear rate (which should stabilize under refinement, since it's no longer
sitting on a literal geometric singularity) against the sharp corner's.

Also see `docs/03_validation.md`'s note that the **fine** mesh's
non-orthogonality (68°) came out notably worse than the base mesh's (44°) —
a real, somewhat counterintuitive side effect of keeping the same grading
ratios at a higher division count. If your own further-refined mesh fails
`checkMesh`, soften the progression ratios rather than assuming the
approach is broken.

## Fillet sensitivity (`cases/fillet/filleted`)

Compare against case 01 **away from the corner region** (guideline Section
4.5: beyond roughly 2-3 capillary radii from the junction, i.e. z outside
roughly [3.75e-4, 5.25e-4]). Away from the corner, the fillet and sharp
cases should agree closely — if they don't, something beyond just the
corner geometry has changed (double check the fillet `.geo`'s BC-relevant
dimensions, like `cap_r` and `cone_entry_r`, weren't accidentally perturbed
by the fillet construction — they shouldn't be, since the fillet is a
purely local modification, but it's worth confirming).

Near the corner, expect the fillet case's peak shear rate to be
**meaningfully lower** than the sharp corner's ≈40,000/s — that's the
fillet doing its job of removing the artificial stress concentration a
literal sharp corner creates. Treat the sharp-corner value as an upper
bound / worst case rather than a precise physical prediction, and the
filleted value as closer to what a real (never perfectly sharp,
manufacturing-wise) spinneret hole would actually see.

## Ea sweep (`cases/sensitivity/Ea_10kJ`, `Ea_25kJ`, `Ea_50kJ`)

Tests how sensitive the two-way-coupled result is to uncertainty in the
dope's activation energy (guideline Section 9 item 6) — relevant since Ea
likely wasn't measured directly for this exact formulation and is being
estimated. Given this fluid's overall coupling effect is small (≈0.02°C
bulk temperature rise per the guideline's own estimate), expect the
velocity/shear-rate fields to barely move across the sweep even at 5x
difference in Ea (10 vs 50 kJ/mol) — if they instead show a large,
qualitatively different response, that's a signal worth investigating
before trusting any single Ea value's result, since it would suggest the
system is more sensitive to this parameter than the underlying physics
estimate suggests it should be.

## n sweep (`cases/sensitivity/n_0.4`, `n_0.5`, `n_0.6`)

Tests sensitivity to uncertainty in the fitted power-law index (guideline
Section 9 item 6). Unlike the Ea sweep, **this one should show a real,
substantial effect** — n directly controls the shape of the velocity
profile and the wall shear rate for a fixed flow rate, so don't be
surprised by meaningfully different numbers at n=0.4 vs 0.6. Use this to
put an honest error bar around your n=0.5 headline numbers: if your
rheology fit's confidence interval on n spans this range, your shear-rate/
pressure-drop predictions should be reported with a correspondingly wide
range, not a single overconfident value.

Note that `nu0`/`nuInf` are **re-derived at each n**, not held fixed — see
`scripts/make_sensitivity_cases.py` for the formula
(`nu = (K/rho) * gammaRate^(n-1)`, evaluated at the same γ̇_floor=10/s and
γ̇_ceiling=141,000/s used for the n=0.5 baseline fit). This matters: if you
instead swept n while holding nu0/nuInf fixed at their n=0.5 values, you'd
be testing an inconsistent, nonphysical fluid at n≠0.5, not genuine
rheology-fit uncertainty.
