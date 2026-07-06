// =============================================================================
// spinneret_final.geo
// 5-degree wedge mesh of a wet-spinning capillary die, for OpenFOAM.
//
// Geometry: cone (half-angle 8 deg, length 0.45 mm) feeding a straight
// capillary (L/D = 1, D = 50 um). Flow is along +Z; the Z-axis is the
// centreline (r = 0).
//
// Wedge: the profile is pre-rotated -2.5 deg about Z, then swept +5 deg,
// so the wedge spans -2.5 deg to +2.5 deg and its centre-plane sits
// exactly on the XZ plane (y = 0). OpenFOAM's wedge boundary condition
// requires this; it is also why earlier 0->5 deg attempts failed with
// "wedge patch0 centre plane does not align with a coordinate plane".
//
// Surface identification (confirmed by Volume{}/Surface{} bounding-box
// queries, not guessed - see project diagnostics):
//   Extrude{Surface{S};...} returns [0]=new top surface, [1]=volume,
//   [2],[3],...=lateral surfaces in curve-loop order. This is the
//   official Gmsh convention (per the Gmsh mailing list / reference
//   manual), and was verified directly against this geometry's own tags.
// =============================================================================

// ---- Parameters (metres) ----
cap_r        = 2.5e-5;            // capillary radius, 25 um
cap_L        = 5.0e-5;            // capillary length,  50 um (L/D = 1)
cone_L       = 4.5e-4;            // cone length, 0.45 mm
half_ang     = 8.0;               // cone half-angle, degrees
cone_entry_r = cap_r + cone_L * Tan(half_ang * Pi / 180);

z_junc = cone_L;                  // z at cone-capillary junction
z_out  = cone_L + cap_L;          // z at outlet

// ---- Mesh resolution ----
n_rad   = 28;                     // cells across the radius (coarse: -50% total cells)
n_cone  = 57;                     // cells along the cone (coarse)
n_cap   = 28;                     // cells along the capillary (coarse)
n_wedge = 1;                      // must be 1 for an OpenFOAM wedge

// ---- Wedge angle: profile pre-rotated -2.5 deg, swept +5 deg ----
half_wedge = 2.5 * Pi / 180;
cx =  Cos(half_wedge);
sy = -Sin(half_wedge);

// =============================================================================
// POINTS
// Axis points (r = 0) are unaffected by the rotation.
// Wall points are placed at theta = -2.5 deg: x = r*cos(2.5deg), y = -r*sin(2.5deg)
// =============================================================================
Point(1) = {0.0,                   0.0,        0.0,    1e-7};  // axis, inlet
Point(2) = {cone_entry_r*cx, cone_entry_r*sy,  0.0,    1e-7};  // wall, inlet
Point(3) = {cap_r*cx,        cap_r*sy,         z_junc, 1e-7};  // wall, junction
Point(4) = {0.0,                   0.0,        z_junc, 1e-7};  // axis, junction
Point(5) = {0.0,                   0.0,        z_out,  1e-7};  // axis, outlet
Point(6) = {cap_r*cx,        cap_r*sy,         z_out,  1e-7};  // wall, outlet

// =============================================================================
// LINES
// =============================================================================
Line(1) = {1, 2};   // inlet radial
Line(2) = {2, 3};   // cone wall
Line(3) = {3, 4};   // cone-cap junction (shared, internal)
Line(4) = {4, 1};   // cone axis
Line(5) = {4, 5};   // cap axis
Line(6) = {5, 6};   // outlet radial
Line(7) = {6, 3};   // cap wall

// =============================================================================
// SURFACES (back faces of the wedge, at theta = -2.5 deg)
// =============================================================================
Curve Loop(1) = {1, 2, 3, 4};
Plane Surface(1) = {1};          // cone back face

Curve Loop(2) = {3, 5, 6, 7};
Plane Surface(2) = {2};          // capillary back face

// =============================================================================
// TRANSFINITE MESHING
// =============================================================================
Transfinite Curve{1} = n_rad  + 1 Using Progression (1.0/1.1);   // axis->wall, fine at wall
Transfinite Curve{3} = n_rad  + 1 Using Progression 1.1;          // wall->axis, fine at wall
Transfinite Curve{6} = n_rad  + 1 Using Progression (1.0/1.1);   // axis->wall, fine at wall

Transfinite Curve{2} = n_cone + 1 Using Progression (1.0/1.08);  // inlet->junc, fine at junc
Transfinite Curve{4} = n_cone + 1 Using Progression 1.08;         // junc->inlet, fine at junc

Transfinite Curve{5} = n_cap  + 1 Using Progression 1.1;          // junc->out, fine at junc
Transfinite Curve{7} = n_cap  + 1 Using Progression (1.0/1.1);   // out->junc, fine at junc

Transfinite Surface{1} = {1, 2, 3, 4};
Recombine Surface{1};

Transfinite Surface{2} = {3, 4, 5, 6};
Recombine Surface{2};

// =============================================================================
// EXTRUDE +5 deg about the Z-axis (from theta=-2.5 to theta=+2.5)
//
// Gmsh's Extrude return convention for Extrude{Surface{S};...}:
//   out[0] = new "top" surface  (here: the genuine front face at +2.5 deg)
//   out[1] = new volume
//   out[2..] = lateral surfaces, one per bounding curve, in curve-loop order
//
// cone_vol  (Surface{1}, loop {1,2,3,4}):
//   cone_vol[0] = front face (theta=+2.5)        -> wedge_front
//   cone_vol[1] = volume
//   cone_vol[2] = lateral from Line 1             -> INLET
//   cone_vol[3] = lateral from Line 2             -> CONE WALL
//   cone_vol[4] = lateral from Line 3             -> JUNCTION (internal)
//
// cap_vol  (Surface{2}, loop {3,5,6,7}):
//   cap_vol[0] = front face (theta=+2.5)          -> wedge_front
//   cap_vol[1] = volume
//   cap_vol[2] = lateral from Line 3 (same junction face as cone_vol[4])
//   cap_vol[3] = lateral from Line 6              -> OUTLET
//   cap_vol[4] = lateral from Line 7              -> CAP WALL
// =============================================================================

cone_vol[] = Extrude { {0,0,1}, {0,0,0}, 5*Pi/180 }
{
    Surface{1};
    Layers{n_wedge};
    Recombine;
};

cap_vol[] = Extrude { {0,0,1}, {0,0,0}, 5*Pi/180 }
{
    Surface{2};
    Layers{n_wedge};
    Recombine;
};

// =============================================================================
// PHYSICAL GROUPS  -> become OpenFOAM patch names
//
// The junction face (cone_vol[4] = cap_vol[2], same tag) is internal
// between the two volumes and must not be assigned to any Physical Surface.
// =============================================================================

Physical Volume("fluid") = {cone_vol[1], cap_vol[1]};

Physical Surface("wedge_back")  = {1, 2};                       // theta = -2.5 deg
Physical Surface("wedge_front") = {cone_vol[0], cap_vol[0]};    // theta = +2.5 deg

Physical Surface("inlet")  = {cone_vol[2]};
Physical Surface("outlet") = {cap_vol[3]};
Physical Surface("wall")   = {cone_vol[3], cap_vol[4]};

// =============================================================================
// MESH OPTIONS
//
// Mesh.SaveAll = 0 is REQUIRED here. If "Save all elements" is enabled
// (either via this option or a host application's GUI default, e.g.
// SimFlow's gmsh wrapper), Gmsh's MSH2 writer discards the physical-group
// tag on every element and writes 0 instead - even though $PhysicalNames
// still lists the correct names. gmshToFoam then reads regPhys=0 for
// every face and cell, which is exactly the "Mapping region 0 to Foam
// patch 0" / single patch0 symptom. Setting it explicitly here overrides
// any GUI-level default so the physical region tags are written correctly.
// =============================================================================
Mesh.SaveAll                 = 0;
Mesh.ElementOrder            = 1;
Mesh.RecombinationAlgorithm  = 1;
Mesh.RecombineAll            = 1;
Mesh.Smoothing                = 10;
