// PROTOTYPE. C door to PMP's hole filling.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
    double *points; int pointCount;
    int *triangles; int triangleCount;
    int droppedFaces;   // faces PMP refused because they would make the mesh non-manifold
    int filled, failed; // boundary loops
    int largestLoop;    // edges in the longest boundary loop
} PMPFillResult;
PMPFillResult pmp_fill(const double *points, int pointCount, const int *triangles, int triangleCount);
void pmp_fill_free(PMPFillResult result);
#ifdef __cplusplus
}
#endif
