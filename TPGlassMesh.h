#ifndef TPGlassMesh_h
#define TPGlassMesh_h

#include <math.h>

// The grid that bends what is behind the glass along its edge, like the rim of a lens.
// Plain C, so its numbers can be checked off the device.
//
// A vertex says "draw what is at `from` over here, at `to`", both as fractions of the layer's size.
// The memory layout is the one Core Animation's mesh transform takes (CGPoint, then x y z; faces
// with four corners and four weights).
typedef struct { double fromX, fromY, toX, toY, toZ; } TPGlassVertex;
typedef struct { unsigned int corner[4]; float weight[4]; } TPGlassFace;

enum {
    kTPGlassArcSteps = 12,                             // steps per quarter circle
    kTPGlassRings    = 8,                              // steps from the edge to the flat middle
    kTPGlassMaxColumns  = 2 * (kTPGlassArcSteps + 1),
    kTPGlassMaxVertices = 2 * kTPGlassMaxColumns * (kTPGlassRings + 1),
    kTPGlassMaxFaces    = 2 * (kTPGlassMaxColumns - 1) * kTPGlassRings + 2 * kTPGlassRings + kTPGlassMaxColumns - 1
};

static inline unsigned int TPGlassVertexIndex(int half, int column, int ring) {
    return (unsigned int)((half * kTPGlassMaxColumns + column) * (kTPGlassRings + 1) + ring);
}

// Rounded rectangle w x h with corner radius r (r == h / 2 is a capsule). Within `band` points of
// the edge the picture is taken from further inside, `shift` points at the very edge and nothing
// at the end of the band; the middle isn't changed. Returns the number of faces, 0 when the shape
// is too small. The vertex count is always kTPGlassMaxVertices (unused ones are zero).
static inline int TPGlassBuildMesh(double w, double h, double r, double band, double shift,
                                   TPGlassVertex *vertices, TPGlassFace *faces) {
    if (r > h / 2) r = h / 2;
    if (r > w / 2) r = w / 2;
    if (band > r) band = r;
    if (w < 8 || h < 8 || r < 2 || band < 1) return 0;
    for (int i = 0; i < kTPGlassMaxVertices; i++) vertices[i] = (TPGlassVertex){ 0, 0, 0, 0, 0 };

    // Columns run along the upper half of the outline, from the left side over the top to the right.
    // Points where two corners would meet (the ends of a capsule, the top of a circle) are used
    // once, so no face collapses.
    int first = h / 2 - r > 0.5 ? 0 : 1, columns = 0;
    for (int side = 0; side < 2; side++) {
        for (int n = first; n <= kTPGlassArcSteps; n++) {
            int step = side ? kTPGlassArcSteps + first - n : n;
            if (side && step == kTPGlassArcSteps && w / 2 - r < 0.5) continue;
            double angle = M_PI_2 * step / kTPGlassArcSteps;           // 0 = sideways, 90° = straight up
            double outX = side ? cos(angle) : -cos(angle), outY = -sin(angle);
            double centerX = side ? w - r : r;
            for (int ring = 0; ring <= kTPGlassRings; ring++) {
                // The outermost ring lies 1 pt outside, so the rounded clipping never shows a gap.
                double part = pow((double)ring / kTPGlassRings, 1.4);
                double depth = ring ? band * part : -1;
                double source = fmax(depth, 0) + shift * (1 - part) * (1 - part);
                double x = centerX + outX * (r - depth), y = r + outY * (r - depth);
                double fx = centerX + outX * (r - source), fy = r + outY * (r - source);
                vertices[TPGlassVertexIndex(0, columns, ring)] = (TPGlassVertex){ fx / w, fy / h, x / w, y / h, 0 };
                vertices[TPGlassVertexIndex(1, columns, ring)] = (TPGlassVertex){ fx / w, 1 - fy / h, x / w, 1 - y / h, 0 };
            }
            columns++;
        }
    }

    // Every face lists its corners in the same turning direction.
    int count = 0;
#define TP_FACE(a, b, c, d) faces[count++] = (TPGlassFace){ { (a), (b), (c), (d) }, { 0, 0, 0, 0 } }
    for (int c = 0; c + 1 < columns; c++) {
        for (int k = 0; k < kTPGlassRings; k++) {
            TP_FACE(TPGlassVertexIndex(0, c, k), TPGlassVertexIndex(0, c + 1, k),
                    TPGlassVertexIndex(0, c + 1, k + 1), TPGlassVertexIndex(0, c, k + 1));
            TP_FACE(TPGlassVertexIndex(1, c, k + 1), TPGlassVertexIndex(1, c + 1, k + 1),
                    TPGlassVertexIndex(1, c + 1, k), TPGlassVertexIndex(1, c, k));
        }
        TP_FACE(TPGlassVertexIndex(0, c, kTPGlassRings), TPGlassVertexIndex(0, c + 1, kTPGlassRings),
                TPGlassVertexIndex(1, c + 1, kTPGlassRings), TPGlassVertexIndex(1, c, kTPGlassRings));
    }
    for (int k = 0; k < kTPGlassRings; k++) {
        int last = columns - 1;
        TP_FACE(TPGlassVertexIndex(0, 0, k), TPGlassVertexIndex(0, 0, k + 1),
                TPGlassVertexIndex(1, 0, k + 1), TPGlassVertexIndex(1, 0, k));
        TP_FACE(TPGlassVertexIndex(0, last, k + 1), TPGlassVertexIndex(0, last, k),
                TPGlassVertexIndex(1, last, k), TPGlassVertexIndex(1, last, k + 1));
    }
#undef TP_FACE
    return count;
}

#endif
