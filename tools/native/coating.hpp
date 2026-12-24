#pragma once
#include "film.hpp"
#include <godot_cpp/variant/packed_vector4_array.hpp>

namespace viscera {
// A chart follows a material surface through rigid-body motion, including
// the separation of boards. Distances are local metres, amounts are ml.
class Coating {
    struct Cell {
        float wet=0, fixed=0, change=0;
        bool active=false;
    };
    struct Transfer { int target; float amount; };
    struct Chart {
        int width=0, height=0, row=0;
        Vector3 u,v,n,center;
        float dx=0, dy=0, ml_per_mm=0;
        bool curved=false, disc=false;
        std::vector<Cell> grid;
        std::vector<int> active;
        std::vector<Transfer> flow;
        std::vector<Vector3> normals;
        void add(int k,float amount);
        int address(int i,int j) const;
        Vector3 surface(int i,int j) const;
        Vector3 normal(int i) const { return curved?normals[i]:n; }
    };
    struct Bead {
        float amount=0;
        Vector3 point,normal;
    };
    Vector3 half;
    bool round,prepared=false;
    std::array<Chart,6> charts;
    std::array<Bead,48> edges;
    PackedByteArray pixels;
    int width=0,height=0,tick=0;
    float idle=0;
    int face(const Vector3 &n) const;
    void runoff(int id,int k,const Vector3 &q,const Vector3 &n,float amount);
public:
    struct Release { Vector3 q,n; float ml; };
    bool dirty=false;
    bool pending=false;
    Coating(const Vector3 &radii,bool cylinder);
    void stain(const Vector3 &point,const Vector3 &normal,const Vector3 &incident,float ml);
    void prepare(const Vector3 &down);
    void advance(const Vector3 &down,float dt,std::vector<Release> &out);
    void encode();
    godot::RID destination;
    void upload();
    Dictionary collect(int surface);
    double stored() const;
};
}
