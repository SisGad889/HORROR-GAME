#pragma once

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/vector3i.hpp>
#include <array>
#include <cstdint>
#include <vector>

namespace viscera {
// Sparse surface nets. Accumulate a compact kernel at each active liquid
// sample. Only the six boundary edges of occupied lattice points are visited.
class StreamMesh {
    using Point=godot::Vector3;
    using Grid=godot::Vector3i;
    static constexpr int HASH_SIZE=1<<17;
    static constexpr float STEP=.0136f;
    static constexpr float ISO=.314f;
    static constexpr uint64_t stride[3]={1ULL,1ULL<<20,1ULL<<40};
    struct alignas(16) Cell {
        uint64_t key=0;
        uint32_t version=0;
        int vertex=-1;
        float field[4]={}; // outward gradient, then density
        Point normal() const { return Point(field[0],field[1],field[2]); }
    };
    struct Active {
        int address;
        Grid grid;
    };
    std::vector<Cell> table;
    std::vector<Active> used;
    std::vector<Point> vertices,normals;
    std::vector<int32_t> indices;
    uint32_t version=0;
    int count=0;
    static uint64_t encode(const Grid &g);
    int locate(uint64_t key) const;
    int vertex(uint64_t key,const Grid &corner);
    void boundary(uint64_t key,const Grid &origin,int axis,int direction);
public:
    void reset();
    void add(const Point &center,float radius,float magnitude=1.f);
    void polygonize();
    bool has_faces() const { return !indices.empty(); }
    godot::Array pack() const;
};
}
