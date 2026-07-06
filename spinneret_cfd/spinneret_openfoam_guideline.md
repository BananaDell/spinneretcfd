# Single-Hole Spinneret CFD in OpenFOAM v2312
### A Workflow Guideline for Non-Newtonian, Non-Isothermal, Laminar Flow of a PAN/DMAc Dope

**Fluid:** 20% PAN in DMAc, power-law rheology (K = 20 Pa·s⁰·⁵, n = 0.5), two-way temperature–viscosity coupling
**Geometry:** 8° half-angle conical entry (0.45 mm) + straight capillary (L/D = 1, D = 50 µm), 5° wedge mesh
**Targets:** radial and axial shear-rate, temperature, and pressure fields for one hole of a 6000-hole spinneret

> **What this document is:** a methodology and decision-record — the reasoning behind each modeling choice, the exact dictionaries/models to configure and why, the ways this specific case is likely to fail, and how to build confidence in the result without duplicating your CFD work.
> **What this document is not:** a ready-to-run case. No `0/`, `constant/`, or `system/` file is written out in full — you build those from the logic here. A few short fragments are shown only where prose alone would be genuinely ambiguous.
> **Version note:** all solver/dictionary references are for OpenCFD/ESI OpenFOAM v2312 (`openfoam.com`), confirmed against v2306/v2012/v2412 documentation and release notes. This is a **different codebase** from the OpenFOAM Foundation's independently-numbered v11/v12/v13 (`openfoam.org`) — if you search for help and land on a Foundation page, dictionary names and solver lists (`momentumTransport` vs `turbulenceProperties`, `foamRun` vs `simpleFoam`/`rhoSimpleFoam`) will not match what's below.

---

## Table of Contents

1. [Scope and How to Use This Document](#1-scope-and-how-to-use-this-document)
2. [Problem Recap and Governing Numbers](#2-problem-recap-and-governing-numbers)
3. [Rheology Strategy](#3-rheology-strategy)
4. [Geometry and Mesh](#4-geometry-and-mesh)
5. [Case Setup Workflow](#5-case-setup-workflow)
6. [Discretization and Solution Controls](#6-discretization-and-solution-controls)
7. [Convergence Strategy](#7-convergence-strategy)
8. [Failure Modes](#8-failure-modes)
9. [Robustness and Validation Plan](#9-robustness-and-validation-plan)
10. [Post-Processing in ParaView](#10-post-processing-in-paraview)
11. [Suggested Execution Order](#11-suggested-execution-order)
12. [References](#12-references)

---

## 1. Scope and How to Use This Document

The objective is a single-hole, steady, laminar, non-Newtonian, non-isothermal CFD model of dope flow through one spinneret orifice (8° cone + L/D = 1 capillary), producing radial and axial profiles of shear rate, temperature, and pressure, with two-way coupling between temperature and viscosity.

Two inputs govern everything downstream and neither is backed by measured data yet:

- **Rheology:** power law with K = 20 Pa·s⁰·⁵, n = 0.5, taken directly as the consistency index (i.e., 200 Poise = apparent viscosity at γ̇ = 1 s⁻¹). No multi-point flow curve is available.
- **Temperature sensitivity:** no measured activation energy for viscosity. This guideline uses a literature-informed default and treats it as a swept parameter, not a known constant.

Because of this, the guideline is written around **sensitivity bands, not single answers** — every result should be reported as "for K=20, n=0.5, Ea=X" with a stated range on the ones you didn't measure, not as an unqualified number. Section 9 gives the specific sweeps to run.

---

## 2. Problem Recap and Governing Numbers

### 2.1 Confirmed geometry (cross-checked directly against your `.msh`, not just the `.geo` script)

| Quantity | Value |
|---|---|
| Cone half-angle | 8° |
| Cone length | 0.45 mm |
| Cone entry radius | 88.24 µm (entry diameter 176.5 µm) |
| Capillary radius / diameter | 25 µm / 50 µm |
| Capillary length (L/D = 1) | 50 µm |
| Wedge angle | 5° total, ±2.5° about y = 0 |
| Mesh | 4680 hex + 120 axis-prism = 4800 cells; wall- and junction-clustered |

### 2.2 Fluid and flow

| Property | Value |
|---|---|
| ρ | 980 kg/m³ |
| Cp | 1899 J/kg·K |
| k (thermal conductivity) | 0.187 W/m·K |
| Rheology | Power law, K = 20 Pa·s⁰·⁵, n = 0.5 |
| Inlet temperature | 60 °C (333.15 K) |
| Flow rate, one hole | 6 L/h ÷ 6000 = **16.67 µL/min = 0.278 mm³/s = 2.778×10⁻¹⁰ m³/s** |

### 2.3 Numbers worth knowing before you build the case

These follow from a 1-D lubrication-type calculation (locally-fully-developed power-law flow, integrated along the taper) using the Rabinowitsch–Mooney relation. They are not a substitute for the CFD — they exist so you have an independent number to check your first converged run against, and so you know what magnitude of result to expect.

| Quantity | Cone inlet | Capillary |
|---|---|---|
| Mean velocity | 1.14 cm/s | 14.15 cm/s |
| True (power-law) wall shear rate | 643 s⁻¹ | **28,294 s⁻¹** |
| Apparent wall viscosity | 0.79 Pa·s (7.9 Poise) | 0.12 Pa·s (1.2 Poise) |
| Generalized (Metzner–Reed) Reynolds number | — | **0.047** |

| Quantity | Value |
|---|---|
| Pressure drop, cone | 0.271 bar |
| Pressure drop, capillary | 0.135 bar |
| **Total pressure drop, one hole** | **≈ 0.41 bar (5.9 psi)** |
| Lumped adiabatic bulk temperature rise (ΔP/ρCp) | **≈ 0.02 °C** |
| Radial thermal conduction time in capillary (R²/α) | 6.22 ms |
| Residence time in capillary (L/V) | 0.35 ms |

Four things fall out of this that shape every modeling decision below:

1. **Re ≈ 0.05.** Inertia is not a secondary effect here, it's irrelevant — this is creeping (Stokes) flow, by roughly one and a half orders of magnitude of margin. Laminar isn't an assumption worth re-checking; it's essentially guaranteed.
2. **Because inertia drops out, the momentum equation is exactly linear in the pair (velocity field, pressure).** For a *purely shear-rate-dependent* viscosity, this means the velocity and shear-rate **fields** are fixed entirely by Q and n — K only rescales the pressure field. This is why the Q1 ambiguity in our earlier discussion only threatened pressure and temperature, not the shear-rate maps. **Once you add temperature-dependent viscosity (per your answer to keep two-way coupling), this clean separation breaks**, because now the local viscosity — and hence the velocity field — depends on the local temperature, which depends on dissipation, which depends on viscosity. It's a real feedback loop, not just a bookkeeping detail; Section 3.3 and Section 7 both come back to this.
3. **The bulk temperature rise is small — about 0.02 °C** for the confirmed K = 20. Don't be surprised if the converged case shows a modest temperature field; that's very likely correct given these inputs, not a sign that dissipation was set up wrong. It's still worth resolving properly, because:
4. **Conduction (6.2 ms) is ~18× slower than residence time (0.35 ms) in the capillary.** There is not enough time for heat generated near the wall to spread to the centerline before the fluid exits. Expect a **radially skewed, entrance-dominated temperature profile** (hottest near the wall) rather than a smooth, relaxed one — this is the actual physically interesting result, even though the bulk-averaged rise is small. A 1-D lumped estimate would completely miss this; it's the reason the full CFD is worth running.

The apparent-viscosity ratio between the cone-inlet wall and the capillary wall is about **6.6×**; including the near-axis region (shear rate → 0 by symmetry), the true range spanned by the fluid across the whole domain is much larger still, bounded only by whatever floor/ceiling you set on the rheology model (Section 3.2).

---

## 3. Rheology Strategy

### 3.1 Why plain power law is risky specifically at your two extremes

A power law has no floor or ceiling: μ = Kγ̇ⁿ⁻¹ → ∞ as γ̇ → 0 and → 0 as γ̇ → ∞. Your domain hits both extremes hard — shear rate is essentially zero along the entire axis (by symmetry) and 643–28,294 s⁻¹ at the wall depending on axial position, with a probable local spike above 28,294 s⁻¹ right at the sharp cone–capillary corner (Section 4.2). A bare power-law `viscosityModel` needs hard-clipped `nuMin`/`nuMax` to stay finite, which is numerically workable but throws away derivative continuity exactly at the clip — a common, quiet source of stalled SIMPLE convergence.

### 3.2 Recommended base model: BirdCarreau, parameterized to *regularize* your existing power law — not to introduce new physics you can't support

You don't have a multi-point flow curve, so there's no honest way to independently fit BirdCarreau's four parameters (ν₀, ν∞, k, n) — that would just be trading one guess (a hard-clipped power law) for four guesses dressed up as a fancier model. What *is* legitimate without new data: use BirdCarreau purely as a **smooth regularization of the same K = 20, n = 0.5 curve**, matching it exactly in the shear-rate range you actually operate in (643–28,294 s⁻¹) and only bending away from it below and above that range, where a real fluid can't follow a power law anyway.

OpenFOAM's `BirdCarreau` model (`constant/turbulenceProperties`, under `laminar { model generalizedNewtonian; viscosityModel BirdCarreau; ... }`) takes the form

```
ν(γ̇) = ν∞ + (ν0 − ν∞)·[1 + (k·γ̇)²]^((n−1)/2)
```

Note this is the classical **Carreau** model (Yasuda exponent fixed at 2) — OpenFOAM does not expose a free Yasuda exponent out of the box, which is one less parameter you'd have had to guess anyway.

**Recipe used to build the numbers below:** pick a "floor" shear rate at least a decade below the lowest wall shear rate anywhere in your domain (643 s⁻¹ at the cone inlet) — this guarantees the plateau only ever engages in the low-shear core near the axis, never at a wall you're trying to characterize. Set `k = 1/γ̇_floor`, and evaluate ν₀ from your existing power law *at that floor rate*, so the two curves are identical everywhere above it.

| γ̇_floor | k (Carreau time constant) | ν₀ | equivalent dynamic viscosity |
|---|---|---|---|
| 5 s⁻¹ | 0.2 s | 9.13×10⁻³ m²/s | 89.4 Poise |
| **10 s⁻¹ (recommended)** | **0.1 s** | **6.45×10⁻³ m²/s** | **63.3 Poise** |
| 50 s⁻¹ | 0.02 s | 2.89×10⁻³ m²/s | 28.3 Poise |

For ν∞, evaluate the same power law at roughly 5× your highest expected wall shear rate (≈141,000 s⁻¹) as a high-shear safety net: **ν∞ ≈ 5.4×10⁻⁵ m²/s**. This is not a physical second Newtonian plateau you're claiming exists — it's a numerical backstop positioned far enough past your operating range that it shouldn't engage in practice; treat any run where it *does* engage broadly across the domain as a sign something upstream (mesh, BCs) is wrong, not as a legitimate result.

**Run the plain power law (with `nuMin`/`nuMax` bounds set at the same floor/ceiling shear rates) as a Tier-1 baseline regardless.** The two should agree almost exactly in the wall region and differ only near the axis. If they don't agree in the wall region, something in the setup — not the rheology choice — is the problem.

### 3.3 Temperature–viscosity coupling: three routes, ranked by robustness, not by sophistication

This is the single hardest piece of the whole case, and it's worth being direct about that rather than presenting a false sense of a turnkey answer: even a recent published die-flow study using this same class of physics (Bird–Carreau + Arrhenius + viscous dissipation, on an extrusion die) ended up writing a **custom solver modification** rather than assembling it from stock dictionaries. That doesn't mean it can't be done in configuration — it means you should expect to validate the coupling mechanism carefully before trusting it, and you should have a fallback ready. Three tiers, in the order to actually attempt them:

**Tier A — Isothermal rheology, one-way T output (build and converge this first, always).**
Solve momentum with BirdCarreau evaluated at a fixed 60 °C, get a converged velocity/shear-rate field, then solve temperature with viscous dissipation as a source computed from that fixed viscosity field. No feedback loop, so it converges like any linear-ish scalar transport problem. This is not a placeholder to throw away — it's your control case. Given the ~0.02 °C bulk rise implied by K = 20, a rough check with realistic literature activation energies (Section 3.4) suggests the coupling correction on top of Tier A is likely to be small in *this specific* base case (a few tenths of a percent on viscosity for the bulk rise, more like several percent only very close to the wall where local heating is concentrated). That's a genuine, useful finding on its own, and it means if Tier B/C prove fragile, reporting Tier A with an estimated coupling correction is a legitimate fallback, not a cop-out.

**Tier B — Two-way coupled, compressible/native route (attempt first for the full coupled case).**
Keep `rhoSimpleFoam` + `rhoConst` (Section 5). OpenFOAM's generalized-Newtonian framework is documented to support exactly this for compressible flow: the strain-rate-dependent shape function (your regularized BirdCarreau) is applied on top of a **temperature-dependent viscosity supplied by the thermophysical `transport` model** — this is the same mechanism that produces "Cross-WLF" when CrossPowerLaw is paired with a WLF transport model, which is the standard approach in injection-molding CFD. The out-of-the-box compressible `transport` options are `const`, `sutherland` (gas-only, not applicable here), `polynomial`, and `tabulated`. Neither is a native "Arrhenius," so build the T-dependence yourself: evaluate your Arrhenius shift (Section 3.4) at a handful of temperatures spanning your expected operating range and either fit a low-order `polynomial` (2nd–3rd order is almost always enough over a narrow range) or feed a `tabulated` mu(T) — the latter is more transparent since there's no fit error, at the cost of generating a small table. **Before trusting this for the real case, run a single-point validation**: fix the whole domain at one uniform temperature away from 60 °C and confirm the resulting viscosity field matches your hand-calculated Arrhenius-shifted BirdCarreau curve. If it doesn't, the parameter substitution isn't wired the way you expect, and you should drop to Tier C rather than debug blind.

**Tier C — Two-way coupled, incompressible/legacy route (fallback if Tier B's validation check fails).**
OpenFOAM has a purpose-built, tutorial-matched pair for exactly this: the `ArrheniusBirdCarreau` transport model (`constant/transportProperties`, e.g. `transportModel ArrheniusBirdCarreau;` with `alpha`, `Talpha`, `nu0`, `nuInf`, `k`, `n`) combined with the `energyTransport` function object, which solves a simplified convection–conduction(–source) equation for temperature on top of any incompressible solver, with the source coming from the same `viscousDissipation` fvOption. Run momentum (simpleFoam) and the passive-scalar energy equation together, iterating: `energyTransport` updates T using the current viscosity/dissipation field, `ArrheniusBirdCarreau` updates viscosity using the current T field, repeat until both stop changing. This is a real, documented, tested combination (`$FOAM_TUTORIALS/incompressible/pimpleFoam/RAS/TJunctionArrheniusBirdCarreauTransport`) — lower implementation risk than Tier B — at the cost of (a) OpenCFD flags the underlying `transportProperties`-based viscosity-model route for eventual deprecation (still functional as of v2312), and (b) the coupling is via a function object rather than a fully monolithic equation set, so it's a looser (Picard-style) iteration than Tier B's, and needs the same under-relaxation care described in Section 7.

**Tier D — Fully custom (mention only; not the recommended path given "no code").** A dedicated Bird–Carreau–Arrhenius momentum-transport class, coded and compiled, is what real published die-flow studies have done when they needed shift-factor behavior baked directly into the strain-rate argument (not just the prefactor). Keep this in your back pocket if Tiers B and C both prove unstable or physically wrong on the validation check — but don't start here.

### 3.4 Temperature sensitivity (Ea): another parameter you don't have — treat it the same way as K

No measured activation energy exists for this dope. Literature gives a wide net: general flow activation energies for small-molecule liquids run roughly 10–30 kJ/mol, while neat polymer melts often exceed 50–100 kJ/mol; concentrated polymer *solutions* (closer to your case than a neat melt) tend to sit at the lower end of that range or below it, sometimes down to just a few kJ/mol depending on the specific polymer–solvent pair. There isn't a single defensible number to hard-code.

**Recommendation:** run the two-way coupled case at three values spanning this range — e.g., 10, 25, and 50 kJ/mol — and report all three, exactly as you should for K and n. The table below (computed for the ~0.02 °C bulk rise implied by your confirmed K) shows why this matters less at the bulk level than it might near the wall:

| Ea | ΔT = 0.02 °C (bulk, this case) | ΔT = 1 °C (illustrative) | ΔT = 5 °C (illustrative) |
|---|---|---|---|
| 10 kJ/mol | −0.02% viscosity | −1.1% | −5.2% |
| 25 kJ/mol | −0.05% | −2.7% | −12.5% |
| 50 kJ/mol | −0.11% | −5.3% | −23.4% |

Given the bulk rise really is only ~0.02 °C, the *domain-averaged* effect of temperature on viscosity is likely negligible in this specific base case — the coupling matters more where local near-wall temperature could plausibly run higher than the bulk average (Section 2.3, point 4), and it will matter increasingly as you move to the future L/D and flow-rate variations you mentioned, where dissipation scales up. Build the coupling now as requested; just don't be surprised if it moves the needle only slightly for *this* geometry and flow rate specifically — that's a real result, not evidence of a bug.

---

## 4. Geometry and Mesh

### 4.1 What's already confirmed good (no action needed)

Direct parsing of `spinneret_final3.msh` (not just the `.geo` comments) confirms: all dimensions match the intended geometry exactly (Section 2.1); every boundary and volume element carries a correct, non-zero physical-group tag (the `Mesh.SaveAll = 0` fix you applied worked — no stray `defaultFaces` patch will appear); the wedge is exactly symmetric about y = 0; and the mesh is wall- and junction-clustered as intended. This is a solid starting mesh. The remaining items are about what to do *with* it, not fixes to it.

### 4.2 The sharp corner: build a filleted variant and treat it as a sensitivity study, not a one-off fix

You've confirmed the design intent is a sharp corner; manufacturing reality is unknown. A sharp, re-entrant corner at the cone–capillary junction is a classic seat for a local stress/shear-rate singularity in creeping flow — the true mathematical solution has the shear rate diverging right at that corner. In a finite-volume mesh this shows up as a peak value that keeps climbing as you refine locally, never settling — which is a real risk to your "peak shear rate" number specifically, since a non-converging local value is not a usable design number.

Build a second mesh variant with a small fillet at the junction (start with something like 2–5 µm radius — a plausible EDM/drill-tolerance scale, though you don't have a manufacturing number to anchor it to) and run both:

- If the wall shear rate and temperature profiles away from the immediate corner (say, more than 2–3 capillary radii from the junction) are indistinguishable between sharp and filleted, the corner detail doesn't matter for your reported profiles, and you can note the sharp-corner peak value as a known numerical artifact rather than a physical result.
- If they *do* differ meaningfully away from the corner too, the fillet is doing real fluid-mechanical work (redistributing the entrance flow), and you need the real manufacturing radius before the peak-shear-rate number can be trusted — worth chasing down with whoever runs the EDM/drilling process, even approximately.

Either way, report the sharp-corner peak value only after confirming it doesn't keep changing under mesh refinement local to that corner (see 4.4).

### 4.3 `gmshToFoam` conversion workflow

1. Convert: `gmshToFoam spinneret_final3.msh` (MSH format 2.2 ASCII, which is what you have — no version conversion needed).
2. **Immediately open `constant/polyMesh/boundary` and manually change `wedge_front` and `wedge_back` from the generic `patch` type that `gmshToFoam` assigns by default to type `wedge`.** This step is not automatic no matter what the physical-surface name suggests, and it's the single most common point of failure for Gmsh-built axisymmetric wedges. Since your `.geo` comments show you already debugged the centre-plane alignment error once, this is likely already a known step — just don't let it slip on a re-mesh for the future L/D variants.
3. Confirm `inlet`, `outlet`, and `wall` all came in as generic `patch` type — correct for `inlet`/`outlet` (their real behavior is set per-field in `0/U`, `0/p`, `0/T`, not at the patch-type level) and easy to leave as-is for `wall` too. No manual edits needed here given the clean tagging confirmed in 4.1.
4. Re-run `checkMesh` after the boundary edit, not before — `wedge` validity (planarity, symmetry about a coordinate plane) is only checked once the type is correctly set, and this is exactly where the "wedge patch centre plane does not align with a coordinate plane" class of error would resurface if anything regressed.

### 4.4 `checkMesh` review — what to actually look at, not just "Mesh OK"

Default OpenFOAM thresholds: **max non-orthogonality 70°**, **max skewness 4**. A "Mesh OK" verdict only means you're under these — it doesn't mean zero non-orthogonality. Given the mesh is a structured, transfinite revolve with only an 8° taper, expect non-orthogonality to be low overall (likely well under 20°), with the local maximum sitting right at the cone–capillary junction where the wall direction changes abruptly. Specifically check:

- **Max non-orthogonality location**, not just its value — if it's at the junction corner (expected) versus somewhere unexpected (a sign of a mesh-generation issue elsewhere).
- **Aspect ratio near the wall.** The wall-adjacent radial cell size works out to well under 100 nm given the grading in your `.geo`, against axial cell sizes on the order of a micron or more — this is a legitimate, intentional boundary-layer-style mesh, but confirm `checkMesh`'s aspect ratio isn't flagging it as pathological (default threshold is very lenient, 1000, so this is unlikely to trip, but worth a glance).
- **Cell volume ratio / smoothness of the grading**, especially right at the cone/capillary block interface, since that's where two independently-graded transfinite blocks meet.

### 4.5 Mesh independence — do this before trusting any absolute number

Given how thin the wall cells already are, the base mesh is likely close to adequate, but "likely" isn't "confirmed." Build one coarser and one finer variant (e.g., ±50% cell count via `n_rad`, `n_cone`, `n_cap` in the `.geo`, keeping the grading ratios fixed) and compare peak wall shear rate, outlet bulk temperature, and total pressure drop across all three. Report the finest mesh's values with the coarse-to-fine change as your discretization-error estimate, not just the finest mesh's raw numbers.

---

## 5. Case Setup Workflow

### 5.1 Case structure and solver choice (recap and rationale)

Use **`rhoSimpleFoam`** as the base solver — steady, compressible-framework, and it carries a full energy equation, which plain `simpleFoam` does not. To make a compressible solver behave like your incompressible liquid:

- `thermoType`: `heRhoThermo` / `pureMixture` / **`equationOfState rhoConst`** (density pinned at 980 kg/m³ regardless of p or T — this is the standard trick for representing an incompressible liquid inside OpenFOAM's compressible framework, and it's what the built-in `squareBendLiqNoNewtonian` tutorial does for exactly this class of problem).
- `thermo hConst` (constant Cp = 1899 J/kg·K, the value you have).
- `transport`: **`polynomial`** rather than `const`. The classic `const` transport model back-derives thermal conductivity from viscosity and a Prandtl number (`kappa = Cp·mu/Pr`) — since your real momentum viscosity comes from the BirdCarreau block, not from thermo, that would force you into a fabricated, physically meaningless Pr just to land on k = 0.187 W/m·K. `polynomial` transport takes independent 8-coefficient sets for `mu` and `kappa`, so set `kappaCoeffs<8>` to the constant 0.187 (all higher terms zero) and stop worrying about what the `mu` entry "means" — it's a placeholder once `generalizedNewtonian` takes over the momentum equation (Tier A/B), or the actual T-dependent reference viscosity curve if you're building Tier B's coupling (Section 3.3).
- If pursuing **Tier C** instead (Section 3.3), the solver changes to `simpleFoam` (no thermo package at all), viscosity comes from `constant/transportProperties` (`transportModel ArrheniusBirdCarreau`), and temperature comes from the `energyTransport` function object rather than a built-in energy equation.

### 5.2 `constant/turbulenceProperties` (not `momentumTransport` — confirm this filename against your installed version if in doubt)

```
simulationType laminar;
laminar
{
    model           generalizedNewtonian;
    viscosityModel  BirdCarreau;
    nu0             6.45e-03;   // from Section 3.2 recipe, gamma_floor = 10 1/s
    nuInf           5.4e-05;
    k               0.1;
    n               0.5;
}
```
This is illustrative, not literal — re-derive the exact values if you change the floor shear rate, mesh, or flow rate. Run the plain `powerLaw` viscosity model (with matching `nuMin`/`nuMax`) as your Tier-1 cross-check, in a separate case directory, not as a substitute.

### 5.3 `system/fvOptions` — viscous dissipation must be added explicitly

The base compressible energy equation does **not** include shear heating unless you switch it on. Add the `viscousDissipation` fvOption (applied over the whole fluid cell zone, `selectionMode all` or an explicit `cellZone`/`cellSet` covering the entire domain). This is the single easiest thing to silently omit — the symptom is a suspiciously flat or purely-conductive-looking temperature field with no wall-peaked structure, even though you've set everything else up "correctly."

### 5.4 Boundary conditions

| Patch | U | p (or p_rgh) | T |
|---|---|---|---|
| `inlet` | fixed value, uniform, magnitude from Q = 0.278 mm³/s over the inlet area (or `flowRateInletVelocity` if you'd rather specify volumetric flow directly and let OpenFOAM compute the profile) | zeroGradient | fixedValue, 333.15 K |
| `outlet` | zeroGradient (or `inletOutlet` for backflow safety) | fixedValue, 0 gauge | zeroGradient (or `inletOutlet` with the inlet value as the backflow value) |
| `wall` | noSlip | zeroGradient | **zeroGradient** — this *is* your adiabatic condition; do not use `fixedValue` here or you'll silently impose an isothermal wall instead of an insulated one |
| `wedge_front` / `wedge_back` | type `wedge` (geometric, not a physics BC — set once at the patch-type level in `constant/polyMesh/boundary`, not per-field) | `wedge` | `wedge` |

A note on the inlet velocity profile: your domain starts right at the cone entrance, with no upstream plenum modeled. A uniform (plug) inlet profile is a standard, defensible simplification here — the cone is long relative to its own entry diameter, giving the flow room to adjust — but it is a simplification. If early results look sensitive to exactly how the inlet profile is specified, extending the domain a short distance upstream with a straight or gently-flared inlet section is the fix, not fiddling with the inlet BC type.

### 5.5 Initialization strategy

Don't initialize from a uniform zero-velocity field and expect a strongly shear-thinning, low-Re case to find its way there smoothly on its own — see Section 7 for why. Initialize with a rough guess consistent with the mean velocities in Section 2.3 (uniform axial velocity scaled appropriately in the cone vs. capillary regions is enough; it doesn't need to be exact) and T = 333.15 K everywhere. This shortens the transient the SIMPLE iteration has to fight through before the nonlinear viscosity model finds a consistent state.

---

## 6. Discretization and Solution Controls

### 6.1 `fvSchemes`

- **`divSchemes`**: at Re ≈ 0.05, numerical diffusion from an upwind scheme is not going to be your accuracy bottleneck the way it would be in a convection-dominated flow — but the viscosity field varies by orders of magnitude cell-to-cell near the wall, and that's where scheme choice actually matters. Use a bounded scheme for `div(phi,U)` (`bounded Gauss linearUpwind grad(U)` is a reasonable default) to avoid unbounded overshoots interacting badly with the strongly nonlinear viscosity.
- **`laplacianSchemes`**: use `Gauss linear corrected` (or `limited corrected 0.5` if non-orthogonality near the junction corner turns out to be on the higher side per `checkMesh`) — this term carries the viscous stress and thermal conduction, both central to what you're trying to resolve.
- **`interpolationSchemes`**: `linear` is fine given the mesh is not badly skewed away from the one corner.
- **`snGradSchemes`**: match the correction level chosen for `laplacianSchemes`.

### 6.2 `fvSolution` — SIMPLE controls and relaxation

Non-Newtonian SIMPLE cases need noticeably more conservative under-relaxation than a Newtonian case on the same mesh, because the viscosity field itself is part of the nonlinearity being iterated, not just velocity–pressure coupling. Reasonable starting points: `p` 0.3, `U` 0.5–0.7, `T` 0.7–0.9 (Tier A) or as low as 0.3–0.5 (Tier B/C, where T feeds back into viscosity — see 7.3). Expect to need more SIMPLE iterations than a comparable Newtonian case, not fewer, even though the physical problem (Stokes flow) sounds simpler.

**Also under-relax the viscosity update itself**, not just the solved fields — if your build allows a relaxation factor on the generalized-Newtonian viscosity calculation (or you're doing the Tier C lagged coupling by hand), blend 50–70% of the new viscosity field with the previous iteration's rather than taking the new value outright, especially once temperature dependence is switched on (Section 7.3).

### 6.3 Convergence — residuals are necessary, not sufficient

Standard residual drop (1e-5 to 1e-6 for `p`, `U`; similar for `T`) is the floor, not the finish line. Because K, n, and Ea are all uncertain inputs, what you actually want is confidence that the **converged fields themselves have stopped moving**, which residuals alone don't guarantee in a strongly nonlinear viscosity problem. Track, iteration-by-iteration, until flat:

- Maximum wall shear rate (the number most exposed to the sharp-corner issue in 4.2)
- Outlet bulk-mean temperature
- Total pressure drop (compare against the ≈0.41 bar lubrication estimate in Section 2.3 as a live sanity check while the case is still running)

If residuals have dropped six orders of magnitude but any of these three is still drifting, keep iterating — the residual metric can look converged while the nonlinear viscosity/temperature feedback is still slowly relaxing.

---

## 7. Convergence Strategy

### 7.1 Why n = 0.5 from a cold start is a real risk, not a theoretical one

Shear-thinning SIMPLE cases are well known to resist converging when started directly at the target (low) power-law index, because early SIMPLE iterations — before the velocity field has settled into anything physical — can produce transient shear rates and hence transient viscosities wildly different from the eventual converged state, and a strongly shear-thinning model amplifies whatever noise is in that transient. This is documented practitioner experience, not a hypothetical: shear-thinning OpenFOAM tutorials with n in a similar range recommend exactly the fix below when a case refuses to converge from cold.

### 7.2 Continuation on n (and, separately, on flow rate)

If Tier 1 (isothermal, plain power law or BirdCarreau) doesn't converge cleanly from a cold start:

1. Solve the case as **Newtonian** first (n = 1, viscosity = your ν₀ constant) to full convergence. This is a much better-behaved problem and gives you a physically reasonable initial field.
2. Restart from that solution, step n partway toward 0.5 (e.g., 0.8, then 0.65, then 0.5), re-converging at each step before moving on.
3. If flow-rate-driven (rather than n-driven) instability shows up instead — more likely if you later push to higher throughputs for the L/D study — ramp Q from a small fraction of the target up to 100% in stages the same way, rather than imposing the full flow rate from iteration one.

This costs more wall-clock time than a single cold-start attempt that happens to work, but it's far more reliable, and it gives you intermediate solutions (the Newtonian case, in particular) that are useful cross-checks in their own right.

### 7.3 Continuation on the temperature–viscosity feedback (Tier B/C specifically)

Once Tier A (isothermal rheology, converged) is in hand, don't switch on full two-way coupling in one step:

1. Start from the converged Tier A fields.
2. Enable the T-dependent viscosity term but heavily under-relax its contribution initially (Section 6.2) — effectively let temperature "warm up" the viscosity field gradually across iterations rather than snapping to the fully-coupled state immediately.
3. Gradually relax the under-relaxation itself toward the production value (Section 6.2) as the coupled fields stabilize.
4. Watch the same three tracked quantities from Section 6.3 through this transition specifically — this is the point in the whole simulation most likely to oscillate or diverge, since you now have two nonlinear feedback loops (viscosity–shear-rate and viscosity–temperature) operating on top of each other rather than one.

If it won't stabilize even with heavy under-relaxation, that's the signal to fall back from Tier B to Tier C (or from whichever tier you're on to Tier A with a post-hoc coupling estimate), rather than continuing to push relaxation factors lower and lower in search of convergence — past a point, that's masking a setup problem rather than solving one.

---

## 8. Failure Modes

Organized by where in the workflow they show up, roughly in the order you'll encounter them.

### 8.1 Mesh and conversion

| Symptom | Likely cause | What to do |
|---|---|---|
| `checkMesh` reports wedge patch errors ("centre plane does not align...") | `wedge_front`/`wedge_back` still typed `patch` after `gmshToFoam` | Manually retype in `constant/polyMesh/boundary` (Section 4.3) — this doesn't happen automatically |
| Unexpected `defaultFaces` patch appears | A boundary face didn't get a physical-group tag during meshing | Not currently an issue for this mesh (verified all 9800 boundary faces are tagged) — but re-check this after any re-mesh for the L/D study |
| Peak wall shear rate keeps climbing under local mesh refinement near the junction, never settling | Real re-entrant-corner singularity in the sharp-corner geometry (Section 4.2) | Report the value only after confirming grid-independence *away* from the corner; pursue the filleted variant if the true peak matters for your design decision |
| `checkMesh` non-orthogonality or skewness elevated specifically at the cone/capillary block interface | Two independently-graded transfinite blocks meeting at a slope discontinuity | Usually acceptable given the gentle 8° taper — confirm it's under the 70°/4 thresholds and isn't the global maximum by a wide margin |

### 8.2 Rheology and momentum-equation numerics

| Symptom | Likely cause | What to do |
|---|---|---|
| Viscosity (or pressure) blows up / solution diverges near the axis | Power-law viscosity unbounded as γ̇ → 0, no `nuMin`/`nuMax` (or BirdCarreau `nuInf`) set, or set too loosely | Always bound the model (Section 3.2); confirm the bounds are wide enough not to clip the *real* wall-region behavior |
| SIMPLE stalls or oscillates from a cold start with n = 0.5 | Shear-thinning nonlinearity amplifying early transient noise | Continuation on n (Section 7.2) — solve Newtonian first, step n down |
| Computed pressure drop or shear rate is off by a suspicious clean factor (10×, 100×) from the Section 2.3 estimate | Dimensional inconsistency in the power-law/BirdCarreau input — OpenFOAM's dimension-checking for these coefficients is effectively bypassed (the coefficients are declared with nominal kinematic-viscosity dimensions regardless of `n`, so a units mistake won't be caught automatically) | Recompute the expected wall shear rate and apparent viscosity by hand (Section 2.3's method) and compare before trusting the CFD number |
| BirdCarreau plateau visibly active in the near-wall region, not just near the axis | Floor shear rate (γ̇_floor) chosen too close to the actual wall shear rate | Move the floor down at least a decade below the *local minimum* wall shear rate anywhere in the domain (643 s⁻¹ at the cone inlet), not just below the capillary value |

### 8.3 Thermal / coupling

| Symptom | Likely cause | What to do |
|---|---|---|
| Temperature field is flat, or purely conduction-shaped with no wall-peaked structure | `viscousDissipation` fvOption not added — the base energy equation doesn't include shear heating automatically | Explicitly add it (Section 5.3); confirm by checking that a run with it removed gives a visibly different (flatter) T field as a sanity check |
| Thermal conductivity comes out wrong / inconsistent with the 0.187 W/m·K input | Using `const` transport and back-deriving kappa via an arbitrary Prandtl number | Use `polynomial` (or `tabulated`) transport and set kappa directly (Section 5.1) |
| Two-way coupled case (Tier B/C) oscillates or diverges even with reasonable relaxation | Two stacked nonlinear feedback loops (viscosity–shear-rate and viscosity–temperature) destabilizing each other | Converge Tier A first, bring in T-dependence gradually with heavy relaxation (Section 7.3); if it still won't settle, fall back a tier rather than chasing lower and lower relaxation factors |
| Tier B viscosity field doesn't match hand-calculated Arrhenius-shifted values under a controlled, fixed-temperature test | The compressible thermo→generalizedNewtonian parameter substitution isn't wired the way assumed | Don't proceed to the coupled run until this validation check (Section 3.3, Tier B) passes; drop to Tier C if it doesn't |
| Reported bulk ΔT is tiny (~0.02 °C) and looks "wrong" compared to intuition about viscous heating in polymer processing | It's likely correct for these specific inputs — Section 2.3 derives this independently from a lumped energy balance | Don't force a bigger number by adjusting inputs without justification; if a larger ΔT is expected from separate process knowledge, that's a sign K = 20 (or the assumed Ea) may need re-examination, not the CFD |

### 8.4 Solver architecture and OpenFOAM-version confusion

| Symptom | Likely cause | What to do |
|---|---|---|
| Tutorials/forum answers reference `foamRun`, `incompressibleFluid`, or a `constant/momentumTransport` file that doesn't exist in your installation | Content is for the OpenFOAM **Foundation** lineage (v11/v12/v13), not OpenCFD/ESI v2312 | Confirm you're reading OpenCFD/ESI documentation (`doc.openfoam.com`, `openfoam.com`) — `simpleFoam`/`rhoSimpleFoam` and `constant/turbulenceProperties` are current in v2312 |
| `simpleFoam` runs but temperature never appears anywhere | `simpleFoam` has no energy equation at all, by design | Use `rhoSimpleFoam` (Section 5.1), not `simpleFoam`, for any case needing T |

### 8.5 Scope limitation worth stating alongside any final result

The single-hole model assumes every one of the 6000 holes sees an identical flow rate and inlet temperature. In the real spinneret, distribution across holes depends on the upstream manifold/distribution-plate design, which is outside this model's domain. Any absolute number you report (pressure drop, peak shear rate) is conditional on that assumption — worth a one-line caveat wherever these numbers get used for a design decision.

---

## 9. Robustness and Validation Plan

Pulling the checks scattered through this document into one sequence. None of these require external data you don't have — they're internal consistency checks.

1. **Mesh independence** (Section 4.5): ±50% cell count, compare peak shear rate / outlet T / total ΔP.
2. **Fillet sensitivity** (Section 4.2): sharp vs. ~2–5 µm filleted corner, compare profiles away from the immediate corner region.
3. **Rheology model cross-check** (Section 3.2): plain power law vs. regularized BirdCarreau should agree in the 643–28,294 s⁻¹ operating range; disagreement there flags a setup error, not a modeling choice.
4. **Analytical cross-check** (Section 2.3): compare your converged CFD pressure drop against the ≈0.41 bar lubrication-theory estimate. These won't match exactly — the lubrication estimate ignores the corner and any entrance/exit effects the CFD captures — but they should be the same order of magnitude and, once the sharp-corner contribution is understood, plausibly close. A large, unexplained discrepancy (2×, 10×) means something in the case setup is wrong before it means power-law theory doesn't apply.
5. **Global energy balance cross-check.** For your *converged* solution, compute ρCp·(T_bulk,out − T_in) from the actual field output and compare it against (ΔP − ΔKE) from the same run (ΔKE is the bulk kinetic-energy change between inlet and outlet, ½ρ(V_out² − V_in²) ≈ 10 Pa here — negligible, but compute it from your own converged velocities rather than assuming). These two numbers come from independent parts of the solve (momentum vs. energy) and should agree to within your convergence tolerance if viscous dissipation is being computed and applied consistently. This is a strong, nearly-free check — much more powerful than residuals alone for catching a `viscousDissipation` fvOption that's technically present but wired to the wrong field or region.
6. **Parameter sensitivity sweeps** (Sections 3.2–3.4): report K/n as a base case with an explicit note on how the single-point origin of "200 Poise" limits confidence; sweep Ea across 10/25/50 kJ/mol for the coupled runs; consider a coarse sweep on n itself (e.g., 0.4/0.5/0.6) if there's any appetite for it, given n also came from assumption rather than measurement.
7. **Physical-validity flag, not a numerical check:** no-slip at the wall is standard but not guaranteed at ~28,000 s⁻¹ — recent Polyflow-based spinneret studies explicitly discuss wall slip as a real risk at comparable shear rates. Nothing to fix in the model now, but worth flagging in any write-up of results as a known assumption, and worth keeping in mind if a real measured pressure drop ever becomes available to compare against (a measured ΔP noticeably lower than predicted would be a classic wall-slip signature).

---

## 10. Post-Processing in ParaView

### 10.1 Getting shear rate onto the mesh

OpenFOAM's generalized-Newtonian framework computes strain rate internally to evaluate viscosity, but doesn't necessarily write a `shearRate` (or `strainRate`) field to disk by default — don't assume it's there. The most robust, version-independent path: open the case in ParaView (via the `.foam` reader), apply a **Gradient** filter to `U`, then a **Calculator** filter computing the standard generalized shear-rate invariant:

```
sqrt(2) * mag( strain-rate tensor )   where   strain-rate = symmetric part of grad(U)
```

i.e., γ̇ = √(2·tr(D·D)) with D = ½(∇u + ∇uᵀ) — this is the same invariant the viscosity model itself uses, so it's directly comparable to the K, n (or BirdCarreau) curve you configured. Cross-check a handful of computed values against the analytical wall values in Section 2.3 (28,294 s⁻¹ in the capillary, 643 s⁻¹ at the cone inlet) before trusting the field everywhere.

### 10.2 Radial profiles at multiple axial stations

Use **Plot Over Line**, placed from the axis (r = 0) to the wall, at a handful of fixed z stations you actually care about (e.g., cone inlet, cone mid-length, just upstream of the junction, capillary mid-length, outlet). Since the domain is a thin ±2.5° wedge, place each line at the wedge's mid-plane (y = 0) for consistency. Do this for U (axial and radial components), the computed shear-rate field, T, and p at each station — this is what turns into your "how much shear rate/temperature varies radially" figures.

### 10.3 Axial profiles

Two lines cover what you need: one along the wall (r = R(z), following the taper then the constant capillary radius) and one along the centerline (r = 0). Wall-shear-rate-vs-z and centerline-temperature-vs-z are the two most informative axial traces for this geometry.

### 10.4 Pressure drop

Use **Integrate Variables** on the `inlet` and `outlet` patches (or simple point probes at the centroid of each, since velocity/pressure don't vary hugely across such a small cross-section away from the wall) and difference the results. Compare against the ≈0.41 bar estimate from Section 2.3 as part of the validation plan (Section 9, item 4).

### 10.5 Making the wedge easier to look at (cosmetic, not required for the numbers above)

A 5° wedge is awkward to visualize on its own. ParaView's **Reflect** filter (about the y = 0 plane) at least doubles it to a 10° slice for a slightly less needle-thin picture; for a genuinely convincing "full hole" image for a report or presentation, revolve the 2D (r,z) profile through a full 360° externally (or apply Reflect repeatedly / use a rotational extrusion filter) — this is purely for communication, and shouldn't be confused with actually solving the full 3D geometry, which you don't need to given the flow is genuinely axisymmetric.

---

## 11. Suggested Execution Order

1. `gmshToFoam`; manually retype `wedge_front`/`wedge_back` to `wedge`; `checkMesh` (Section 4.3–4.4).
2. Build the case with `rhoSimpleFoam` + `rhoConst` + `polynomial` transport (Section 5.1–5.4); set up BirdCarreau per the Section 3.2 recipe.
3. **Tier 1 baseline, isothermal, Newtonian first** (n = 1) — confirm this converges cleanly and gives sane velocities before touching non-Newtonian behavior at all.
4. Continuation on n down to 0.5 (Section 7.2); confirm convergence via the tracked quantities in Section 6.3, not residuals alone.
5. Cross-check plain power law against regularized BirdCarreau in the operating shear-rate range (Section 3.2, Section 9 item 3).
6. Mesh independence study (Section 4.5) on this converged isothermal case — cheaper to do now than after adding thermal coupling.
7. Fillet sensitivity study (Section 4.2).
8. Add viscous dissipation + energy equation, isothermal rheology (**Tier A**, Section 3.3) — converge and sanity-check against the ≈0.02 °C bulk estimate and the global energy balance (Section 9, item 5).
9. Attempt **Tier B** (compressible, native T-dependence); run the fixed-temperature validation check before trusting it (Section 3.3). Fall back to **Tier C** if that check fails.
10. Bring in T–viscosity coupling gradually (Section 7.3); sweep Ea across 10/25/50 kJ/mol (Section 3.4).
11. Full post-processing pass (Section 10) on the final converged, mesh-independent, sensitivity-bounded case.
12. Report results as ranges tied to the unmeasured inputs (K's single-point origin, n, Ea), not as single numbers — and carry the single-hole/manifold-uniformity caveat (Section 8.5) alongside any figure used for a design decision.

---

## 12. References

**OpenFOAM documentation and release notes (OpenCFD/ESI lineage, matching v2312):**
- OpenFOAM® v20-12 release notes — generalized-Newtonian laminar model (BirdCarreau, Casson, CrossPowerLaw, HerschelBulkley, powerLaw), `constant/turbulenceProperties` syntax, `squareBendLiqNoNewtonian` tutorial reference.
- OpenFOAM® v24-12 release notes — confirms continued, active development of `simpleFoam` in the OpenCFD lineage.
- `doc.openfoam.com/2306/` Quickstart guide — confirms `constant/turbulenceProperties` (not `momentumTransport`) as the current dictionary name.
- OpenFOAM v2312 documentation, `fvOptions` sources — `viscousDissipation` source term.
- OpenFOAM API documentation (`openfoam.com/documentation/guides`) — `polynomialTransport` class (independent mu/kappa coefficient sets).
- OpenFOAM user guides, thermophysical models chapter (v6–v13) — compressible `transport` model list (`const`, `sutherland`, `polynomial`, `tabulated`).
- OpenFOAM® v17-12 release notes — incompressible `ArrheniusBirdCarreau` transport model and `energyTransport` function object, `TJunctionArrheniusBirdCarreauTransport` tutorial.
- OpenFOAM-dev commit history — generalized-Newtonian structure note on compressible strain-rate-dependent viscosity being applied to temperature-dependent (thermo) viscosity (Cross-WLF as the canonical example).
- `doc.cfd.direct` OpenFOAM Foundation user guides (v11–v13) — cited only to establish the *contrast*: `foamRun`/`incompressibleFluid` and `momentumTransport` are Foundation-lineage conventions, not present in OpenCFD/ESI v2312.

**Literature on comparable CFD (spinneret/die flow, polymer rheology, viscous heating):**
- A recent Polyflow-based spinneret redesign study (Polymers, MDPI) — shear-rate/pressure distribution analysis in spinneret capillaries and explicit discussion of wall slip risk at elevated wall shear rates.
- A study relating spinneret capillary geometry (diameter, entry angle, L/D) to fiber mechanical properties — precedent for L/D as a study parameter, with reported effects on fiber toughness in the L/D ≈ 1–2 range.
- Published power-law rheological characterization of PAN copolymer spinning dopes — flow index decreasing with dope concentration, supporting n ≈ 0.5 as plausible (not confirmed) for a 20% dope.
- A published die-flow optimization study implementing a Bird–Carreau–Arrhenius viscosity model with viscous dissipation for non-isothermal polymer die flow — used here as precedent that this physics combination is realistic, and as the source for the observation that a fully rigorous implementation required a custom solver rather than stock dictionaries.
- General references on the Brinkman number as the standard criterion for viscous-heating significance relative to conduction (Br ≳ 1).

*As with any literature-grounded guideline, treat the specific numeric ranges quoted here (activation energy, power-law index for PAN dopes, etc.) as starting points for your own sensitivity studies, not as substitutes for measuring your actual dope.*

