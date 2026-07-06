# Post-processing (ParaView)

Open a case in ParaView with `paraFoam` (run from inside the case directory)
or by loading the `.foam` file it creates.

## Shear rate

OpenFOAM doesn't write shear rate directly. Build it with two filters:

1. **Gradient** filter on `U` → produces the velocity gradient tensor.
2. **Calculator** filter, computing the scalar shear rate from the strain
   rate tensor D = ½(∇u + ∇uᵀ):
   ```
   sqrt(2*(strainRate_0^2 + strainRate_4^2 + strainRate_8^2 +
            2*(strainRate_1^2 + strainRate_2^2 + strainRate_5^2)))
   ```
   (indices are the flattened 3×3 gradient tensor components ParaView's
   Gradient filter outputs — adjust names if you renamed the output array.)

Compare against:
- ~28,300 /s analytical, ~26,400 /s CFD in the fully-developed capillary
  wall region (away from the corner)
- ~40,000 /s at the sharp corner itself (case 01's own peak — see
  `docs/03_validation.md`)

## Radial profiles

Use **Plot Over Line**, from the axis (r=0) to the wall, at the wedge
mid-plane (y=0), at a handful of z-stations:

- Cone inlet (z ≈ 0)
- Cone mid-length (z ≈ 2.25e-4)
- Just upstream of the junction (z ≈ 4.4e-4, to see the corner's influence)
- Capillary mid-length (z ≈ 4.75e-4)
- Outlet (z ≈ 5e-4)

Plot `U` (axial and radial components), shear rate, `T`, and `p` at each.
This is the single most informative way to see the shear-thinning velocity
profile flattening (relative to a parabolic Newtonian profile) that this
fluid's n=0.5 rheology should produce.

## Axial profiles

**Plot Over Line** along the wall (r = R(z), i.e. tracking the cone's taper
then the capillary's constant radius) and separately along the centerline
(r=0), both spanning z=0 to z=5e-4. Wall-shear-vs-z and centerline-T-vs-z
are the two most informative single curves for this geometry.

## Pressure drop

**Integrate Variables** filter, applied separately to the `inlet` and
`outlet` patches, on `p`. Subtract. This automatically area-weights
correctly (see the naive-average pitfall in `docs/03_validation.md` — this
filter avoids it for you).

For the compressible cases (00/02/03), `p` is already in real Pa. For the
incompressible cases (01/01b/04), `p` is kinematic (p/ρ, units m²/s²) —
multiply by ρ=980 kg/m³ to get real Pa before comparing against the ≈0.41
bar analytical estimate or the ≈0.53 bar this project's own CFD run found.

## Visualizing the full picture

This is a 5° wedge, which looks awkward on its own. Two options:

- **Reflect** filter about the y=0 plane to at least double it to a visible
  10° slice.
- For a presentation-quality image, use ParaView's rotational extrusion (or
  export and revolve externally) to build the full 360° picture — bearing
  in mind this is purely visual, since the underlying solution is exactly
  axisymmetric by construction.
