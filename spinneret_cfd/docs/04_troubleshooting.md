# Troubleshooting, by symptom

## "wedge patch centre plane does not align with a coordinate plane"

You're seeing this because a patch is typed `wedge` in
`constant/polyMesh/boundary` but its geometry isn't actually symmetric about
a coordinate plane. This project's `.geo` files already pre-rotate the
profile to ±2.5° specifically to avoid this (see the comments at the top of
`geometry/spinneret_sharp.geo`) — if you're seeing this error anyway, check
that you didn't edit the `.geo` file's rotation, or that `checkMesh` is
being run *after* the retype step, not before (retyping is required first —
`scripts/prepareMesh.sh` does both in the right order).

## `checkMesh` passes, but the solver won't initialize / U or p has no valid BC on wedge_back/wedge_front

`gmshToFoam` always writes `wedge_back`/`wedge_front` as generic `patch`
type — this is normal, not a bug in the mesh. `scripts/prepareMesh.sh`
retypes them; if you converted the mesh manually and skipped that step,
this is why. See `docs/00_START_HERE.md`/the mesh-conversion note in
`docs/03_validation.md` for what "correct" looks like.

## `Unknown laminarModel type generalizedNewtonian` / `Valid laminarModel types: 2(Maxwell Stokes)`

Your OpenFOAM predates v2012 (this exact error is what v1912 gives, and is
how this project confirmed the version boundary — see
`docs/00_START_HERE.md`). If you're meant to be on v2312 and see this, your
container/install isn't actually the version you think it is — check with:

```bash
echo $WM_PROJECT_VERSION
```

## `Unknown fluidThermo type ... heRhoThermo<pureMixture<polynomial<...`

`polynomial` (or `tabulated`) transport is not a registered combination with
`rhoConst` equation of state in the OpenFOAM build tested for this project
— see `docs/00_START_HERE.md`. This project uses `WLF` transport instead
(case 03). To check whether your v2312 install is different (i.e. whether
polynomial+rhoConst has since been added), deliberately trigger the same
error and read through the list it prints:

```bash
# from any case directory with a thermophysicalProperties file:
sed -i 's/transport       .*/transport       bogus;/' constant/thermophysicalProperties
rhoSimpleFoam 2>&1 | grep -A200 "Valid heRhoThermo" | grep -i "polynomial.*rhoConst\|rhoConst.*polynomial"
# (then revert the sed edit!)
```

If that prints anything, `polynomial`+`rhoConst` is available to you and you
can switch case 03 back to the guideline's originally-suggested mechanism if
you prefer it over WLF.

## `error in IOstream "sha1" ... Foam::operator<<(Ostream&, const word&)`

A known, general, version-specific OpenFOAM function-object bug (see
`docs/00_START_HERE.md`) — not something in this project's dictionaries.
Encountered here specifically with the `energyTransport` function object
(case 04). If it blocks you:

- Check whether your exact OpenFOAM point-release has a fix (search the
  OpenFOAM issue tracker for "sha1" + "IOstream" + "functionObject").
- Use Tier B (case 03) instead — it reaches the same two-way-coupled
  physics through the native compressible energy equation, with no
  dependence on this function object.

## SIMPLE diverges (residuals climbing, not falling) after switching from Newtonian to n=0.5

This project's own test converged directly from a cold start, but that's
not guaranteed for every mesh/BC combination — n=0.5 is a substantially
harder nonlinear problem than n=1. Use the continuation ladder (guideline
Section 7.2):

1. Converge fully at n=1 (case 00).
2. Step to n=0.8, initializing from the n=1 field, converge fully.
3. Step to n=0.65, then finally n=0.5, converging fully at each stage.

If it's the *thermally coupled* cases (02/03/04) that diverge rather than
the isothermal ones, the nonlinear T-viscosity feedback is almost certainly
the culprit — lower the `U`/`T` (or `U`/`e`) relaxation factors in
`fvSolution` further (e.g. `U 0.3`, `T`/`e 0.4`) before suspecting anything
else, and converge Tier A (case 02, no feedback) fully first as a
known-good starting point.

## Outlet/inlet average of a field looks way off from the expected value

Check whether you computed a plain (unweighted) average of the patch face
values rather than an area-weighted one. On this project's graded mesh, the
difference is large — see the worked example in `docs/03_validation.md`.
Use ParaView's "Integrate Variables" filter, or divide by the patch's total
face area yourself if scripting it.

## T shows no variation anywhere, dissipation seems to do nothing

Two common causes, both encountered directly in this project's own testing:

1. **`viscousDissipation` fvOption is missing its `fields (...)` entry.**
   It loads without any error either way — this is genuinely easy to miss.
   Check `constant/fvOptions` has `fields (h);`, `fields (e);`, or
   `fields (T);` matching whichever energy variable your case actually
   solves.
2. **You're running plain `simpleFoam` without the `energyTransport`
   function object.** Plain `simpleFoam` has no energy equation at all by
   design — a `0/T` file sitting on disk is not enough on its own; nothing
   in the base solver ever reads it. This is exactly why Tier C (case 04)
   needs `energyTransport` in `system/controlDict`'s `functions` block, and
   why Tiers A/B use `rhoSimpleFoam` instead, which carries a real energy
   equation natively.

## Wall temperature behaving like it's fixed rather than insulated

Check `0/T`'s `wall` boundary condition is `zeroGradient` (adiabatic), not
`fixedValue`. `fixedValue` silently imposes an isothermal wall instead of
the intended insulated one — an easy typo with serious physical
consequences, since it changes the entire thermal boundary condition of the
problem rather than just shifting a number slightly.

## ESI vs. Foundation naming, if you're ever handed a Foundation-flavoured case

This whole project targets ESI/OpenCFD (openfoam.com) naming throughout —
`constant/turbulenceProperties`, `rhoSimpleFoam`/`simpleFoam` as distinct
solvers, etc. OpenFOAM Foundation (openfoam.org, versions 11/12/13) renames
some of these (`constant/momentumTransport`, a unified `foamRun` in place of
several legacy solvers). If you're mixing files from both lineages, that
mismatch — not anything physics-related — is almost always the actual
problem.
