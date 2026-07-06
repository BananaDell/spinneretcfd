// =============================================================================
// spinneret_fillet.geo
// Same 5-degree wedge spinneret die as spinneret_sharp.geo, but with the sharp
// cone-capillary corner replaced by a small tangent fillet arc, per the
// robustness/validation guideline Section 4.2 ("build a filleted variant and
// treat it as a sensitivity study"). Everything else (cone, capillary, wedge,
// resolution) is identical to the sharp-corner base mesh.
//
// FILLET DERIVATION (2D, in the pre-rotated r-z meridional plane, before the
// wedge sweep - same convention as the base file):
//   The cone wall meets the vertical capillary wall at a corner where the
//   wall *tangent direction* changes by exactly `half_ang` (8 deg). For a
//   fillet of radius `fillet_r` connecting two lines that meet at an angle
//   half_ang, standard tangent-line/circle geometry gives:
//     t = fillet_r * tan(half_ang / 2)      (distance back from the corner,
//                                             measured along EACH wall, to
//                                             the tangent point)
//     center O = (cap_r + fillet_r,  z_junc + t)
//     cone-side tangent point:  (cap_r + t*sin(half_ang), z_junc - t*cos(half_ang))
//     cap-side  tangent point:  (cap_r,                   z_junc + t)
//   Sanity check: for half_ang=90 deg this reduces to t=R, the textbook
//   right-angle fillet result. Verified numerically before writing this file.
//
//   The arc is split into two halves at its angular midpoint so the existing
//   two-surface (cone / capillary) transfinite mesh structure - needed
//   because the two regions have different axial resolution - still applies;
//   each surface picks up one half of the arc as part of its wall boundary.
// =============================================================================

// ---- Parameters (metres) ----
cap_r        = 2.5e-5;            // capillary radius, 25 um
cap_L        = 5.0e-5;            // capillary length,  50 um (L/D = 1)
cone_L       = 4.5e-4;            // cone length, 0.45 mm
half_ang     = 8.0;               // cone half-angle, degrees
cone_entry_r = cap_r + cone_L * Tan(half_ang * Pi / 180);

fillet_r     = 3.0e-6;            // fillet radius, 3 um (mid-point of the
                                   // 2-5 um EDM/drill-tolerance range suggested
                                   // in the guideline, Section 4.2). Adjust
                                   // this single line to try other radii.

z_junc = cone_L;                  // z at cone-capillary junction (sharp-corner location)
z_out  = cone_L + cap_L;          // z at outlet

// ---- Mesh resolution (identical to the sharp-corner base mesh) ----
n_rad    = 40;                    // cells across the radius
n_cone   = 80;                    // cells along the cone
n_cap    = 40;                    // cells along the capillary
n_wedge  = 1;                     // must be 1 for an OpenFOAM wedge
n_fillet = 6;                     // cells along EACH fillet half-arc (small,
                                   // curved feature - 6 is ample for a
                                   // 4-degree arc slice this size)

// ---- Wedge angle: profile pre-rotated -2.5 deg, swept +5 deg ----
half_wedge = 2.5 * Pi / 180;
cx =  Cos(half_wedge);
sy = -Sin(half_wedge);

// ---- Fillet geometry (derived, see header) ----
half_ang_rad = half_ang * Pi / 180;
t_fillet     = fillet_r * Tan(half_ang_rad / 2);

r_cone_tan = cap_r + t_fillet * Sin(half_ang_rad);   // cone-side tangent point, r
z_cone_tan = z_junc - t_fillet * Cos(half_ang_rad);   // cone-side tangent point, z

r_cap_tan  = cap_r;                                   // cap-side tangent point, r
z_cap_tan  = z_junc + t_fillet;                       // cap-side tangent point, z

r_center   = cap_r + fillet_r;                        // fillet arc centre, r
z_center   = z_junc + t_fillet;                       // fillet arc centre, z

r_arc_mid  = r_center - fillet_r * Cos(half_ang_rad / 2);  // arc angular midpoint, r
z_arc_mid  = z_center - fillet_r * Sin(half_ang_rad / 2);  // arc angular midpoint, z

// =============================================================================
// POINTS
// Axis points (r = 0) are unaffected by the rotation.
// Wall/fillet points are placed at theta = -2.5 deg: x = r*cos(2.5deg), y = -r*sin(2.5deg)
// =============================================================================
Point(1) = {0.0,                0.0,             0.0,        1e-7};  // axis, inlet
Point(2) = {cone_entry_r*cx,    cone_entry_r*sy, 0.0,        1e-7};  // wall, inlet
Point(4) = {0.0,                0.0,             z_arc_mid,  1e-7};  // axis, at split level (was z_junc; shifted by a sub-micron amount to keep the internal split radial - see note below)
Point(5) = {0.0,                0.0,             z_out,      1e-7};  // axis, outlet
Point(6) = {cap_r*cx,           cap_r*sy,        z_out,      1e-7};  // wall, outlet

Point(7)  = {r_cone_tan*cx, r_cone_tan*sy, z_cone_tan, 1e-8};  // cone-side fillet tangent point
Point(8)  = {r_cap_tan*cx,  r_cap_tan*sy,  z_cap_tan,  1e-8};  // cap-side fillet tangent point
Point(9)  = {r_center*cx,   r_center*sy,   z_center,   1e-8};  // fillet arc centre
Point(10) = {r_arc_mid*cx,  r_arc_mid*sy,  z_arc_mid,  1e-8};  // fillet arc angular midpoint (internal split point)

// =============================================================================
// LINES
// =============================================================================
Line(1) = {1, 2};   // inlet radial
Line(2) = {2, 7};   // cone wall (shortened to stop at the fillet tangent point)
Circle(11) = {7, 9, 10};  // fillet arc, cone-side half
Line(3) = {10, 4};  // internal cone-cap split (now through the arc midpoint, kept radial by placing point 4 at z_arc_mid)
Line(4) = {4, 1};   // cone axis
Line(5) = {4, 5};   // cap axis
Line(6) = {5, 6};   // outlet radial
Line(7) = {6, 8};   // cap wall (shortened to stop at the fillet tangent point)
Circle(12) = {10, 9, 8};  // fillet arc, cap-side half

// =============================================================================
// SURFACES (back faces of the wedge, at theta = -2.5 deg)
// =============================================================================
Curve Loop(1) = {1, 2, 11, 3, 4};
Plane Surface(1) = {1};          // cone back face (now a 5-sided region)

Curve Loop(2) = {3, 5, 6, 7, -12};
Plane Surface(2) = {2};          // capillary back face (now a 5-sided region)

// =============================================================================
// TRANSFINITE MESHING
// Each fillet arc "absorbs" n_fillet of the divisions that used to belong
// entirely to the adjoining straight wall, so the combined corner-to-corner
// point count on each side still matches its opposite side exactly (required
// for a structured/transfinite quad). See header derivation.
// =============================================================================
Transfinite Curve{1}  = n_rad + 1              Using Progression (1.0/1.1);   // axis->wall, fine at wall
Transfinite Curve{3}  = n_rad + 1              Using Progression 1.1;         // wall->axis, fine at wall
Transfinite Curve{6}  = n_rad + 1              Using Progression (1.0/1.1);   // axis->wall, fine at wall

Transfinite Curve{2}  = (n_cone - n_fillet) + 1 Using Progression (1.0/1.08); // inlet->fillet start, fine at end
Transfinite Curve{11} = n_fillet + 1            Using Progression 1;          // fillet arc, cone-side half
Transfinite Curve{4}  = n_cone + 1              Using Progression 1.08;       // junc->inlet, fine at junc (unchanged - opposite side is still the full-length cone axis)

Transfinite Curve{5}  = n_cap + 1               Using Progression 1.1;        // junc->out, fine at junc (unchanged - opposite side is still the full-length cap axis)
Transfinite Curve{7}  = (n_cap - n_fillet) + 1   Using Progression (1.0/1.1); // fillet end->outlet, fine at start
Transfinite Curve{12} = n_fillet + 1            Using Progression 1;          // fillet arc, cap-side half

Transfinite Surface{1} = {1, 2, 10, 4};
Recombine Surface{1};

Transfinite Surface{2} = {10, 4, 5, 6};
Recombine Surface{2};

// =============================================================================
// EXTRUDE +5 deg about the Z-axis (from theta=-2.5 to theta=+2.5)
//
// Same Gmsh Extrude convention as the base file (out[0]=front, out[1]=volume,
// out[2..]=laterals in curve-loop order). A curve lying entirely on the axis
// (Line 4 for the cone, Line 5 for the capillary) produces NO lateral surface
// when revolved - confirmed against the base geometry's own extrude output -
// so it is skipped from the numbering below, exactly as in the base file.
//
// cone_vol (Surface{1}, loop {1, 2, 11, 3, 4}):
//   cone_vol[0] = front face (theta=+2.5)          -> wedge_front
//   cone_vol[1] = volume
//   cone_vol[2] = lateral from Line 1              -> INLET
//   cone_vol[3] = lateral from Line 2               -> WALL (straight cone wall)
//   cone_vol[4] = lateral from Circle 11            -> WALL (fillet, cone-side half)
//   cone_vol[5] = lateral from Line 3               -> JUNCTION (internal - do not tag)
//   (Line 4 is on-axis: no lateral surface produced)
//
// cap_vol (Surface{2}, loop {3, 5, 6, 7, -12}):
//   cap_vol[0] = front face (theta=+2.5)            -> wedge_front
//   cap_vol[1] = volume
//   cap_vol[2] = lateral from Line 3                -> JUNCTION (internal, same face as cone_vol[5] - do not tag)
//   (Line 5 is on-axis: no lateral surface produced)
//   cap_vol[3] = lateral from Line 6                -> OUTLET
//   cap_vol[4] = lateral from Line 7                -> WALL (straight cap wall)
//   cap_vol[5] = lateral from Circle 12             -> WALL (fillet, cap-side half)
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
// =============================================================================

Physical Volume("fluid") = {cone_vol[1], cap_vol[1]};

Physical Surface("wedge_back")  = {1, 2};                       // theta = -2.5 deg
Physical Surface("wedge_front") = {cone_vol[0], cap_vol[0]};    // theta = +2.5 deg

Physical Surface("inlet")  = {cone_vol[2]};
Physical Surface("outlet") = {cap_vol[3]};
Physical Surface("wall")   = {cone_vol[3], cone_vol[4], cap_vol[4], cap_vol[5]};

// =============================================================================
// MESH OPTIONS (identical to the base file - see its comments for why
// Mesh.SaveAll = 0 matters)
// =============================================================================
Mesh.SaveAll                 = 0;
Mesh.ElementOrder            = 1;
Mesh.RecombinationAlgorithm  = 1;
Mesh.RecombineAll            = 1;
Mesh.Smoothing                = 10;
