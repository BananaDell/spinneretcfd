#!/usr/bin/env python3
"""
validate_thermal_shift.py

Guideline Section 3.3's own recommended validation gate for Tier B, made
concrete: fix T uniform at a value away from Talpha=333.15 K with NO flow
and NO dissipation, let the case sit, and confirm the resulting 'nu' field
matches the hand-calculated BirdCarreau-times-WLF-shift value.

This script does the HAND-CALCULATION side. To use it:

  1. Copy case 03 to a scratch folder.
  2. In 0/T, set both internalField and every boundary 'value' to a uniform
     temperature away from 333.15 (this script assumes 353.15 K, i.e. +20 K -
     change T_TEST below to match if you pick a different value).
  3. Remove constant/fvOptions (or empty it) so there's no dissipation source
     pulling T away from your prescribed value.
  4. Run the case for a handful of iterations (it should stay at uniform T
     throughout, since a uniform field satisfying all BCs with no source is
     already a steady solution).
  5. Check the written 'nu' (or 'mu', depending on solver version) field:
     it should be uniform, and should match nu_expected below at whatever
     shear rate the (near-zero, since U~0 with no real flow driving it in
     this diagnostic) flow gives -- for a clean check, ALSO set nu0=nuInf in
     BirdCarreauCoeffs temporarily so the shear-thinning shape term drops out
     entirely and nu = nu0 * shiftFactor(T) exactly, independent of the flow
     field. That isolates the thermal shift from the rheology shape, exactly
     as this script computes it.

Run standalone with no arguments to just print the expected shift table.
"""
import math

# ---- Parameters (must match constant/thermophysicalProperties in case 03) ----
Tr = 333.15     # K, reference temperature
C1 = 1.17662    # WLF constant (Ea=25 kJ/mol linearization - see README)
C2 = 100.0      # K

# ---- Parameters (must match constant/transportProperties in case 04) ----
Talpha = 333.15  # K
alpha  = 0.027093  # 1/K (Ea=25 kJ/mol linearization - see README)


def wlf_shift(T):
    """log10(aT) = -C1*(T-Tr) / (C2 + (T-Tr))"""
    dT = T - Tr
    log_aT = -C1 * dT / (C2 + dT)
    return 10 ** log_aT


def arrhenius_linear_shift(T):
    """shift = exp[-alpha*(T-Talpha)]"""
    return math.exp(-alpha * (T - Talpha))


if __name__ == "__main__":
    print("Temperature-shift factor comparison (Tier B / WLF  vs  Tier C / linearized-Arrhenius)")
    print(f"{'T (K)':>8} {'T (C)':>8} {'WLF aT':>12} {'Arrhenius aT':>14} {'agree?':>8}")
    for T in [313.15, 323.15, 333.15, 343.15, 353.15, 363.15]:
        a_wlf = wlf_shift(T)
        a_arr = arrhenius_linear_shift(T)
        agree = "yes" if abs(a_wlf - a_arr) / a_arr < 0.05 else "CHECK"
        print(f"{T:8.2f} {T-273.15:8.2f} {a_wlf:12.6f} {a_arr:14.6f} {agree:>8}")
    print()
    print("Both should read exactly 1.0 at T=333.15 K (60 C, the reference point)")
    print("and should agree closely within a few K of it (that's the whole point of")
    print("the linearization - see the tutorial README derivation). They will drift")
    print("apart further from Tr since WLF and linearized-Arrhenius are different")
    print("curves that were only matched in SLOPE at Tr, not globally.")
    print()
    print("If you build a case and get 'nu' values that don't match a_wlf * nu0 (or")
    print("a_arr * nu0 for Tier C) at your test temperature, the coupling mechanism")
    print("is not doing what this project assumes -- stop and re-check the dictionary")
    print("structure against the comments in constant/thermophysicalProperties (Tier B)")
    print("or constant/transportProperties (Tier C) before trusting any coupled result.")
