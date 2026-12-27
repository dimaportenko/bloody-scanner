#include "pmpfill.h"
#include "pmp/surface_mesh.h"
#include "pmp/algorithms/hole_filling.h"
#include <cstdlib>
#include <set>
#include <vector>
using namespace pmp;

PMPFillResult pmp_fill(const double *points, int pointCount, const int *triangles, int triangleCount) {
    PMPFillResult r = {};
    SurfaceMesh mesh;
    for (int i = 0; i < pointCount; i++) mesh.add_vertex(Point(points[3 * i], points[3 * i + 1], points[3 * i + 2]));
    for (int i = 0; i < triangleCount; i++) {
        try { mesh.add_triangle(Vertex(triangles[3 * i]), Vertex(triangles[3 * i + 1]), Vertex(triangles[3 * i + 2])); }
        catch (const std::exception &) { r.droppedFaces++; }
    }
    // Holes that touch themselves at a vertex cannot be filled, so remove the faces round such vertices until none are left.
    for (int round = 0; round < 20; round++) {
        std::vector<Vertex> bad;
        for (auto v : mesh.vertices()) if (!mesh.is_isolated(v) && !mesh.is_manifold(v)) bad.push_back(v);
        if (bad.empty()) break;
        for (auto v : bad) if (!mesh.is_deleted(v)) { r.droppedFaces += (int)mesh.valence(v); mesh.delete_vertex(v); }
        mesh.garbage_collection();
    }
    std::set<IndexType> tried;
    for (bool again = true; again;) {
        again = false;
        for (auto h : mesh.halfedges()) {
            if (mesh.is_deleted(h) || !mesh.is_boundary(h) || tried.count(h.idx())) continue;
            int length = 0;
            auto e = h;
            do { tried.insert(e.idx()); length++; e = mesh.next_halfedge(e); } while (e != h);
            if (length > r.largestLoop) r.largestLoop = length;
            try { fill_hole(mesh, h); r.filled++; } catch (const std::exception &) { r.failed++; }
            again = true;
            break;
        }
    }
    mesh.garbage_collection();
    r.pointCount = (int)mesh.n_vertices();
    r.triangleCount = (int)mesh.n_faces();
    r.points = (double *)malloc(sizeof(double) * 3 * (r.pointCount + 1));
    r.triangles = (int *)malloc(sizeof(int) * 3 * (r.triangleCount + 1));
    int i = 0;
    for (auto v : mesh.vertices()) for (int k = 0; k < 3; k++) r.points[i++] = mesh.position(v)[k];
    i = 0;
    for (auto f : mesh.faces()) for (auto v : mesh.vertices(f)) r.triangles[i++] = (int)v.idx();
    return r;
}
void pmp_fill_free(PMPFillResult r) { free(r.points); free(r.triangles); }
