# Spinneret Capillary Die CFD — OpenFOAM v2312 Project

This is a complete, runnable OpenFOAM implementation of the workflow described
in `spinneret_openfoam_guideline.md`: laminar, non-Newtonian, non-isothermal
flow of a 20% PAN/DMAc spinning dope through one hole of a wet-spinning
spinneret (an 8° converging cone feeding a straight capillary, L/D = 1,
D = 50 μm), modeled as a 5° axisymmetric wedge.

**Read `docs/00_START_HERE.md` first.** It explains what in this project was
actually run and verified versus carefully built from specification, which
matters a lot for how much you should trust each piece before relying on it.

## What's included

```
spinneret_cfd/
├── geometry/                    Gmsh .geo sources + a script to mesh all of them
├── cases/
│   ├── templates/                The core physics progression (build these first, in order)
│   │   ├── 00_newtonian_baseline/       Newtonian, isothermal - mesh/solver sanity check
│   │   ├── 01_birdcarreau_isothermal/   n=0.5 BirdCarreau, isothermal - core hydraulics
│   │   ├── 01b_powerlaw_crosscheck/     plain power law, isothermal - rheology cross-check
│   │   ├── 02_tierA_oneway_thermal/     + viscous dissipation, one-way T
│   │   ├── 03_tierB_coupled_compressible/  two-way coupled, native compressible route
│   │   └── 04_tierC_coupled_incompressible/ two-way coupled, incompressible route (RECOMMENDED)
│   ├── mesh_study/               coarse/ and fine/ mesh-independence variants of case 01
│   ├── fillet/                   rounded-corner geometry variant of case 01
│   └── sensitivity/               Ea_10kJ/25kJ/50kJ and n_0.4/0.5/0.6 sweeps
├── scripts/                       shared mesh-prep script, case generators, validation checks
└── docs/                          this documentation set
```

## Quick start (Docker on Mac)

```bash
# One-time: pull the exact version this project was written for
docker pull opencfd/openfoam-default:2312

# From the folder containing this spinneret_cfd/ directory:
docker run --rm -it \
  --platform linux/amd64 \
  --user=1000:1000 \
  --volume="$(pwd):/home/openfoam/work" \
  --workdir=/home/openfoam/work/spinneret_cfd \
  opencfd/openfoam-default:2312 /bin/bash
```

You should land in a shell with OpenFOAM already on `PATH` (try `simpleFoam
-help`). Full details, including why `--platform linux/amd64` is there and
what to do if it's slow, are in `docs/01_docker_setup.md`.

Then, inside the container:

```bash
cd geometry && ./make_all_meshes.sh && cd ..
cd cases/templates/00_newtonian_baseline && ./Allrun && cd ../../..
cd cases/templates/01_birdcarreau_isothermal && ./Allrun && cd ../../..
```

Continue through the cases in numeric order — `docs/02_execution_guide.md`
walks through all of them, what each one is checking, and what "looks right"
should mean at each step.

## Documentation index

| File | What's in it |
|---|---|
| `docs/00_START_HERE.md` | **Read this first.** What was live-tested vs. spec-built, and why it matters |
| `docs/01_docker_setup.md` | Docker/Mac setup, gmsh install inside the container |
| `docs/02_execution_guide.md` | Step-by-step walkthrough of every case, in order |
| `docs/03_validation.md` | The real numbers this project's checks produced, vs. the guideline's analytical estimates |
| `docs/04_troubleshooting.md` | What to do when something fails, organized by symptom |
| `docs/05_postprocessing.md` | ParaView recipes for shear rate, radial/axial profiles, pressure drop |
| `docs/06_sensitivity_studies.md` | How to use and interpret the mesh/fillet/Ea/n sweep cases |

## A note on scope

You asked for everything — the full tier progression plus mesh-independence,
fillet, and Ea/n sensitivity studies — and that's what's here. It's a lot of
moving parts for a single simulation. If you just want one number (say,
capillary wall shear rate) quickly, case `01_birdcarreau_isothermal` alone
gets you there; everything past it is about coupling in thermal effects and
then stress-testing the whole setup's assumptions.
