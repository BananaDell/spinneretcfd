#!/bin/bash
# make_all_meshes.sh
# Regenerates every .msh variant from its .geo source using Gmsh.
# Run this once up front (or any time you edit a .geo file).
#
# Requires: gmsh on PATH (part of the Docker image's package set on most
# distros; if not present, `apt-get install -y gmsh` inside the container).

set -e
cd "$(dirname "$0")"

echo "=== Base (sharp corner, as-provided) ==="
gmsh -3 -format msh2 spinneret_sharp.geo -o spinneret_sharp.msh

echo "=== Coarse (-50% cells, mesh independence) ==="
gmsh -3 -format msh2 spinneret_sharp_coarse.geo -o spinneret_sharp_coarse.msh

echo "=== Fine (+50% cells, mesh independence) ==="
gmsh -3 -format msh2 spinneret_sharp_fine.geo -o spinneret_sharp_fine.msh

echo "=== Fillet (rounded corner, sensitivity study) ==="
gmsh -3 -format msh2 spinneret_fillet.geo -o spinneret_fillet.msh

echo
echo "Done. Cell counts:"
for f in spinneret_sharp spinneret_sharp_coarse spinneret_sharp_fine spinneret_fillet; do
    n=$(awk 'BEGIN{s=0} /\$Elements/{s=1; getline; next} /\$EndElements/{s=0} s && ($2==5||$2==6) {c++} END{print c}' ${f}.msh)
    echo "  ${f}.msh : ${n} volume cells"
done
