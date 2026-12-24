#pragma once
#include <chrono>
#include <godot_cpp/variant/packed_float32_array.hpp>
namespace viscera {
// Inactive until the first profiler read. Open interval counters are
// accumulated across both fluid substeps and all candidates of a contact.
template<int N> struct Timing {
    using Clock=std::chrono::steady_clock;
    bool enabled=false;
    float us[N]={};
    void clear(int begin,int end) {
        if (enabled) for (int i=begin;i<end;i++) us[i]=0;
    }
    void add(int k,int count) { if (enabled) us[k]+=float(count); }
    struct Mark {
        Timing &stage;
        int index;
        Clock::time_point start;
        Mark(Timing &s,int k):stage(s),index(k) {
            if (s.enabled) start=Clock::now();
        }
        void next(int k) {
            if (stage.enabled) {
                auto end=Clock::now();
                stage.us[index]+=std::chrono::duration<float,std::micro>(end-start).count();
                start=end;
            }
            index=k;
        }
        ~Mark() {next(index);}
    };
    godot::PackedFloat32Array read() {
        enabled=true;
        godot::PackedFloat32Array r;
        for (auto v:us) r.push_back(v);
        return r;
    }
};
}
