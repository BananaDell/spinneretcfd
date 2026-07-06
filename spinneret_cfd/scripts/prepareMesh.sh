#!/bin/bash
# prepareMesh.sh <path-to-.msh-file>
#
# Standard mesh-prep sequence for every case in this project:
#   1. gmshToFoam                          - converts the Gmsh mesh
#   2. retype wedge_back/wedge_front        - gmshToFoam always leaves these as
#                                             generic 'patch'; OpenFOAM's wedge
#                                             BC requires 'wedge' explicitly.
#                                             This is *the* most common failure
#                                             point for Gmsh-built axisymmetric
#                                             wedges (guideline Section 4.3/8.1).
#   3. checkMesh                            - run only AFTER the retype, since
#                                             wedge-validity checks (planarity,
#                                             symmetry about a coordinate plane)
#                                             only trigger once the patch type
#                                             is actually 'wedge'.
#
# Usage (from inside a case directory that already has system/controlDict etc.):
#   ../../scripts/prepareMesh.sh ../../geometry/spinneret_sharp.msh
#
# Requires an OpenFOAM environment already sourced (etc/bashrc).

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 <path-to-.msh-file>"
    exit 1
fi

MSHFILE="$1"

if [ -z "$WM_PROJECT_DIR" ]; then
    echo "ERROR: OpenFOAM environment not sourced. Run 'source \$FOAM_ETC/bashrc' (or the"
    echo "equivalent inside your container) before calling this script."
    exit 1
fi

echo "==> Converting $MSHFILE with gmshToFoam"
gmshToFoam "$MSHFILE"

echo "==> Retyping wedge_back / wedge_front to 'wedge' in constant/polyMesh/boundary"
python3 - "$PWD/constant/polyMesh/boundary" << 'PYEOF'
import re, sys
path = sys.argv[1]
with open(path) as f:
    content = f.read()
for name in ["wedge_back", "wedge_front"]:
    pattern = re.compile(r'(' + name + r'\s*\{\s*\n\s*type\s+)patch(;)')
    content, n = pattern.subn(r'\1wedge\2', content)
    if n != 1:
        print(f"WARNING: expected exactly 1 replacement for {name}, made {n}")
        print("Check constant/polyMesh/boundary manually - the patch may already be")
        print("retyped, or gmshToFoam's output format has changed.")
with open(path, "w") as f:
    f.write(content)
print("Retype complete.")
PYEOF

echo "==> Running checkMesh"
checkMesh

echo
echo "==> Done. Review the checkMesh output above:"
echo "    - 'Wedge wedge_back/wedge_front with angle 2.5 degrees' should appear"
echo "      with NO 'centre plane does not align' error."
echo "    - Mesh non-orthogonality should be well under the 70 deg default limit."
echo "    - Max skewness should be well under the 4 default limit."
echo "    - Final line should read 'Mesh OK.'"
