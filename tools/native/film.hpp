#pragma once

#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <memory>
#include <vector>

namespace viscera {
using godot::Array;
using godot::Basis;
using godot::Dictionary;
using godot::PackedByteArray;
using godot::Transform3D;
using godot::Vector3;

// Presentation only. Simulate every film, including those outside the
// camera. A conservative plane test also covers interpolated prop poses.
struct FilmView {
    std::array<godot::Plane,6> sides;
    bool active=false;
    bool sees(Vector3 p,Vector3 half) const {
        if (active) for (const auto &side:sides) {
            if (side.distance_to(p)>half.dot(side.normal.abs())+.18f) return false;
        }
        return true;
    }
};

// Fixed-size tiles are allocated only where a drop has reached a surface.
// One 7 mm square stores mobile liquid depth and a persistent absorbed stain.
// Depth is in millimetres. A millimetre in one cell is 0.049 ml.
class Film {
    static constexpr int N = 128;
    static constexpr int STRIDE = N+2;
    static constexpr float CELL = .007f;
    static constexpr float ML = CELL*CELL*1000.f;
    static constexpr float SPAN = CELL*N;
    static constexpr int MAX_TILES = 224;
    struct Plane {
        Vector3 u, v, n;
        float offset = 0;
    };
    struct Cell {
        float depth = 0;
        float absorbed = 0;
        float change = 0;
        float grain = -1;
    };
    struct Edge {
        int cell, dx, dy;
        float value;
    };
    struct Deposit {
        int x,y;
        float amount;
    };
    std::vector<Deposit> late;
    struct Edits {
        static constexpr int lanes=64;
        static constexpr int words=lanes+1;
        std::array<uint64_t,(STRIDE*STRIDE+63)/64> queued{};
        std::vector<uint32_t> chunks;
        void touch(int offset) { queued[offset/64]|=uint64_t(1)<<(offset%64); }
        void assemble(int layer,const uint8_t *map);
    };
    bool scatter=false;
    struct Tile {
        int plane = -1;
        int x = 0, y = 0;
        std::array<Cell,N*N> cells;
        // Sparse spray can touch opposite corners but leave most of this
        // tile dry. Track mobile liquid and incoming flux in scan order.
        std::array<uint64_t,N*N/64> wet{};
        std::array<uint64_t,N*N/64> settled{};
        PackedByteArray pixels;
        std::unique_ptr<Edits> edits;
        std::vector<float> grooves;
        std::vector<Edge> edges;
        bool defer=false;
        bool processed=false;
        void add_flux(int i,int j,float flux) {
            // Contributions on the shared rim have to be summed in slot
            // order. An interior transfer can be committed immediately.
            if (defer && (i==0 || i==N-1 || j==0 || j==N-1))
                edges.push_back({i+j*N,0,0,flux});
            else cells[i+j*N].change+=flux;
        }
        bool stained = false;
        bool dirty = true;
        bool pending = false;
        bool presented = false;
        float last = 0;
        float dormant = 0;
        // Indices on the same plane. Rebuild whenever the pool changes.
        int adjacent[9] = {-1,-1,-1,-1,-1,-1,-1,-1,-1};
        void include(int i,int j) {
            int index=i+j*N;
            wet[index/64]|=uint64_t(1)<<(index%64);
            stained=true;
        }
        void dry(int i,int j) {
            int index=i+j*N;
            settled[index/64]|=uint64_t(1)<<(index%64);
            wet[index/64]&=~(uint64_t(1)<<(index%64));
        }
        template <typename F> void visit_wet(F visit) {
            for (int k=0;k<int(wet.size());++k) {
                for (uint64_t bits=wet[k];bits;bits&=bits-1) {
                    int index=k*64+__builtin_ctzll(bits);
                    visit(index%N,index/N,cells[index]);
                }
            }
        }
        float volume() const {
            double ml = 0;
            for (const Cell &c : cells) ml += (c.depth+c.absorbed)*ML;
            return float(ml);
        }
    };
    std::vector<int> uploads;
    bool encoded=false;
    std::vector<Plane> planes;
    std::vector<std::unique_ptr<Tile>> tiles;
    // Slot IDs are stable until the tile is replaced. Keep the coordinate
    // index compact so a drop does not page through all 224 wet grids.
    static constexpr int BUCKETS=512;
    std::array<int,BUCKETS> heads{};
    std::array<int,MAX_TILES> next{};
    static int bucket(int plane,int x,int y) {
        return int((uint32_t(plane)*83u+uint32_t(x)*157u+uint32_t(y)*227u)&(BUCKETS-1));
    }
    int plane_id(const Vector3 &p,const Vector3 &normal);
    int tile_id(int plane,int x,int y,bool allocate);
    void link_tile(int index);
    void exchange(Tile &src,int i,int j,int dx,int dy,float gravity);
    void apply_amount(int plane,int x,int y,float amount);
    const Cell &sample(const Tile &t,int x,int y) const;
    float clock = 0;
    float accumulator = 0;
    int stepping = 0;
public:
    double retired_ml = 0;
    void clear();
    void stain(const Vector3 &p,const Vector3 &normal,const Vector3 &velocity,float ml);
    void advance(float dt);
    void encode();
    void enable_scatter(bool on) {
        if (scatter==on) return;
        scatter=on;
        // A failed RD allocation may require switching to ordinary array
        // uploads. Republish every slot, including settled stains.
        if (!on) for (auto &t:tiles) {
            t->edits.reset();
            t->pending=true;
            t->presented=false;
        }
    }
    PackedByteArray dispatch(const FilmView &view,godot::RID patches);
    static int limit() { return MAX_TILES; }
    static int resolution() { return STRIDE; }
    Array collect(const FilmView &view,godot::RID layers={},godot::RID patches={});
    float stored_ml() const;
    int count() const { return int(tiles.size()); }
};
} // namespace viscera
