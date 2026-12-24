#pragma once
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <vector>

namespace viscera {
using namespace godot;

class ScreedBed : public RefCounted {
    GDCLASS(ScreedBed,RefCounted)
    Ref<Image> erosion;
    PackedByteArray pixels;
    int width=0,height=0,channels=0;
    std::vector<Rect2> slabs;
    Color sample(Vector2 uv) const;
protected:
    static void _bind_methods();
public:
    void setup(const Ref<Image> &image,const Array &floor);
    bool grate(Vector3 p,double turn,double end,double margin) const;
    PackedInt32Array wet_hits(const PackedVector3Array &events,const PackedInt32Array &floors,
                              double level,double turn,double end) const;
    double depth(Vector2 p,double level,double turn,double end) const;
};
}
