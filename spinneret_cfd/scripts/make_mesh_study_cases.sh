#!/bin/bash
# make_mesh_study_cases.sh
#
# Generates the mesh-independence (coarse/fine) and fillet-sensitivity case
# folders by cloning 01_birdcarreau_isothermal (the core isothermal
# shear-thinning case) onto each of the other three mesh variants. Same
# physics, same BCs -- ONLY the mesh changes, which is exactly what a mesh-
# or geometry-sensitivity study is supposed to isolate (guideline Section
# 4.2 / 4.5 / 9 items 1-2).
#
# Run this once after geometry/make_all_meshes.sh.

set -e
cd "$(dirname "$0")/.."   # project root

TEMPLATE=cases/templates/01_birdcarreau_isothermal

make_variant () {
    local name="$1"
    local meshfile="$2"
    local dest="cases/mesh_study/${name}"
    echo "==> Building cases/mesh_study/${name}"
    mkdir -p "$(dirname "$dest")"
    rm -rf "$dest"
    cp -r "$TEMPLATE" "$dest"
    rm -rf "$dest"/[1-9]* "$dest"/0.[0-9]* "$dest"/processor* "$dest"/postProcessing "$dest"/log.* \
           "$dest"/constant/polyMesh "$dest"/constant/cellSet "$dest"/constant/fluid* 2>/dev/null || true
    # Point this variant's Allrun at the right mesh file, three levels up from
    # the case folder instead of two (cases/mesh_study/X vs cases/templates/X)
    sed -i "s#\.\./\.\./\.\./geometry/spinneret_sharp\.msh#../../../geometry/${meshfile}#" "$dest/Allrun"
    sed -i "s#NEWTONIAN_CASE=\.\./00_newtonian_baseline#NEWTONIAN_CASE=../../templates/00_newtonian_baseline#" "$dest/Allrun"
}

make_variant "coarse" "spinneret_sharp_coarse.msh"
make_variant "fine"   "spinneret_sharp_fine.msh"

# Fillet variant lives at the same level (it's a geometry change, not a
# resolution change, but built the same way)
mkdir -p cases/fillet
rm -rf cases/fillet/sharp_ref cases/fillet/filleted
cp -r "$TEMPLATE" cases/fillet/filleted
rm -rf cases/fillet/filleted/[1-9]* cases/fillet/filleted/0.[0-9]* cases/fillet/filleted/processor* \
       cases/fillet/filleted/postProcessing cases/fillet/filleted/log.* \
       cases/fillet/filleted/constant/polyMesh cases/fillet/filleted/constant/cellSet \
       cases/fillet/filleted/constant/fluid* 2>/dev/null || true
sed -i "s#\.\./\.\./\.\./geometry/spinneret_sharp\.msh#../../../geometry/spinneret_fillet.msh#" cases/fillet/filleted/Allrun
sed -i "s#NEWTONIAN_CASE=\.\./00_newtonian_baseline#NEWTONIAN_CASE=../../templates/00_newtonian_baseline#" cases/fillet/filleted/Allrun

echo
echo "Done. New case folders:"
echo "  cases/mesh_study/coarse/   (-50% cells, same physics as case 01)"
echo "  cases/mesh_study/fine/     (+50% cells, same physics as case 01)"
echo "  cases/fillet/filleted/     (rounded corner, same physics as case 01)"
echo
echo "Compare each against cases/templates/01_birdcarreau_isothermal directly"
echo "(that IS your sharp-corner, base-resolution reference - no need for a"
echo "separate copy of it)."
