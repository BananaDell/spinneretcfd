#!/usr/bin/env python3
"""
make_sensitivity_cases.py

Generates the Ea and n parameter-sweep cases (guideline Section 9 item 6):

  - Ea sweep: clones 04_tierC_coupled_incompressible at Ea = 10, 25, 50 kJ/mol,
    recomputing the linearized-Arrhenius 'alpha' for each (see tutorial
    README derivation - alpha = Ea/(R*Talpha^2), NOT Ea/R).

  - n sweep: clones 01_birdcarreau_isothermal at n = 0.4, 0.5, 0.6, RE-DERIVING
    nu0 and nuInf at each n from the same K=20 Pa.s^n power law and the same
    gammaFloor=10/s, gammaCeiling=141000/s used for the baseline fit (guideline
    Section 3.2). k (=1/gammaFloor) does not depend on n and is unchanged.

Run from the project root:  python3 scripts/make_sensitivity_cases.py
"""
import os
import re
import shutil
import math

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)

R = 8.314        # J/mol.K
RHO = 980.0      # kg/m3
K_PL = 20.0      # Pa.s^n, power-law consistency (fixed across the n sweep)
GAMMA_FLOOR = 10.0
GAMMA_CEILING = 141000.0
TALPHA = 333.15  # K


def clean_case_dir(path):
    for pat in ["[1-9]*", "0.[0-9]*", "processor*", "postProcessing", "log.*"]:
        for p in __import__("glob").glob(os.path.join(path, pat)):
            shutil.rmtree(p, ignore_errors=True) if os.path.isdir(p) else os.remove(p)
    for sub in ["constant/polyMesh", "constant/cellSet"]:
        shutil.rmtree(os.path.join(path, sub), ignore_errors=True)
    for p in __import__("glob").glob(os.path.join(path, "constant/fluid*")):
        shutil.rmtree(p, ignore_errors=True) if os.path.isdir(p) else os.remove(p)


def fix_relative_paths(allrun_path, prior_case_rewrite=None):
    """cases/sensitivity/X/... is the SAME depth as cases/templates/Y/...
    (both are exactly 3 levels below the project root), so the ../../../
    references to scripts/ and geometry/ that the templates already use are
    copied over verbatim and need NO adjustment. Only an explicit
    prior_case_rewrite (for the n-sweep's NEWTONIAN_CASE reference, which
    points sideways into cases/templates/ rather than up-and-out) is applied
    if given."""
    if not prior_case_rewrite:
        return
    with open(allrun_path) as f:
        content = f.read()
    old, new = prior_case_rewrite
    content = content.replace(old, new)
    with open(allrun_path, "w") as f:
        f.write(content)


# =============================================================================
# Ea sweep (Tier C)
# =============================================================================
print("=== Ea sensitivity sweep (Tier C) ===")
TEMPLATE_C = "cases/templates/04_tierC_coupled_incompressible"

for Ea_kJ in [10, 25, 50]:
    Ea = Ea_kJ * 1000.0
    alpha = Ea / (R * TALPHA ** 2)
    dest = f"cases/sensitivity/Ea_{Ea_kJ}kJ"
    print(f"  Ea = {Ea_kJ} kJ/mol -> alpha = {alpha:.6f} /K  ->  {dest}")
    if os.path.exists(dest):
        shutil.rmtree(dest)
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.copytree(TEMPLATE_C, dest)
    clean_case_dir(dest)

    tp_path = os.path.join(dest, "constant/transportProperties")
    with open(tp_path) as f:
        tp = f.read()
    tp = re.sub(
        r"(alpha\s+\[0 0 0 -1 0 0 0\]\s+)[\d.eE+-]+(;)",
        lambda m: f"{m.group(1)}{alpha:.6f}{m.group(2)}",
        tp,
    )
    with open(tp_path, "w") as f:
        f.write(tp)

    fix_relative_paths(os.path.join(dest, "Allrun"))

# =============================================================================
# n sweep (isothermal rheology)
# =============================================================================
print()
print("=== n sensitivity sweep (isothermal BirdCarreau fit) ===")
TEMPLATE_N = "cases/templates/01_birdcarreau_isothermal"

for n in [0.4, 0.5, 0.6]:
    mu_floor = K_PL * GAMMA_FLOOR ** (n - 1)
    mu_ceiling = K_PL * GAMMA_CEILING ** (n - 1)
    nu0 = mu_floor / RHO
    nuInf = mu_ceiling / RHO
    dest = f"cases/sensitivity/n_{n}"
    print(f"  n = {n} -> nu0 = {nu0:.4e} m2/s, nuInf = {nuInf:.4e} m2/s  ->  {dest}")
    if os.path.exists(dest):
        shutil.rmtree(dest)
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.copytree(TEMPLATE_N, dest)
    clean_case_dir(dest)

    tp_path = os.path.join(dest, "constant/turbulenceProperties")
    with open(tp_path) as f:
        tp = f.read()
    tp = re.sub(r"(nu0\s+)[\d.eE+-]+(;)", lambda m: f"{m.group(1)}{nu0:.6e}{m.group(2)}", tp)
    tp = re.sub(r"(nuInf\s+)[\d.eE+-]+(;)", lambda m: f"{m.group(1)}{nuInf:.6e}{m.group(2)}", tp)
    tp = re.sub(r"(\n\s+n\s+)[\d.eE+-]+(;)", lambda m: f"{m.group(1)}{n}{m.group(2)}", tp)
    with open(tp_path, "w") as f:
        f.write(tp)

    fix_relative_paths(
        os.path.join(dest, "Allrun"),
        prior_case_rewrite=("NEWTONIAN_CASE=../00_newtonian_baseline",
                             "NEWTONIAN_CASE=../../templates/00_newtonian_baseline"),
    )

print()
print("Done. New case folders under cases/sensitivity/:")
print("  Ea_10kJ/  Ea_25kJ/  Ea_50kJ/   (Tier C, alpha recomputed for each)")
print("  n_0.4/    n_0.5/    n_0.6/     (isothermal, nu0/nuInf re-derived for each)")
print()
print("n_0.5 is numerically identical physics to cases/templates/01_birdcarreau_isothermal")
print("(same K=20, same floor/ceiling) - it exists mainly so the three n-sweep runs sit")
print("together for easy comparison/plotting.")
