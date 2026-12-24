#include "echo.hpp"
#include <godot_cpp/classes/audio_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cmath>

namespace viscera {
namespace {
constexpr auto relaxed=std::memory_order_relaxed;
float coefficient(float hz,float rate) {
    return 1.f-std::exp(-6.283185307f*std::clamp(hz,40.f,22050.f)/rate);
}
}

void CorridorEcho::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_paths","paths","direct","cutoff"),&CorridorEcho::set_paths);
    ClassDB::bind_method(D_METHOD("processed"),&CorridorEcho::processed);
}

Ref<AudioEffectInstance> CorridorEcho::_instantiate() {
    Ref<CorridorProcessor> instance;
    instance.instantiate();
    instance->params=settings;
    instance->rate=AudioServer::get_singleton()->get_mix_rate();
    return instance;
}

void CorridorEcho::set_paths(const PackedVector4Array &paths,float direct,float cutoff) {
    const float rate=AudioServer::get_singleton()->get_mix_rate();
    settings->direct.store(std::clamp(direct,0.f,1.3f),relaxed);
    settings->filter.store(coefficient(cutoff,rate),relaxed);
    for (int i=0;i<EchoControls::PATHS;++i) {
        auto &target=settings->target[i];
        if (i<paths.size()) {
            const Vector4 v=paths[i];
            target.seconds.store(std::clamp(v.x,.00015f,.274f),relaxed);
            target.left.store(std::clamp(v.y,-.75f,.75f),relaxed);
            target.right.store(std::clamp(v.z,-.75f,.75f),relaxed);
            target.damping.store(coefficient(v.w,rate),relaxed);
        } else {
            target.left.store(0,relaxed);
            target.right.store(0,relaxed);
        }
    }
}

void CorridorProcessor::_process(const AudioFrame *src,AudioFrame *dst,int32_t count) {
    if (!params || !src || !dst) return;
    params->calls.fetch_add(count,relaxed);
    const float slew=1.f-std::exp(-1.f/(rate*.009f));
    const float direct=params->direct.load(relaxed);
    const float lowpass=params->filter.load(relaxed);
    if (initial) { dry=direct; cutoff=lowpass; }
    std::array<Tap,EchoControls::PATHS> target;
    for (int i=0;i<EchoControls::PATHS;++i) {
        auto &v=params->target[i];
        auto &goal=target[i];
        goal.delay=std::min(v.seconds.load(relaxed)*rate,float(MASK-2));
        goal.left=v.left.load(relaxed);
        goal.right=v.right.load(relaxed);
        goal.damping=v.damping.load(relaxed);
        if (initial) current[i]=goal;
    }
    initial=false;
    for (int k=0;k<count;++k) {
        dry+=slew*(direct-dry);
        cutoff+=slew*(lowpass-cutoff);
        history[cursor]=(src[k].left+src[k].right)*.5f;
        l+=cutoff*(src[k].left-l);
        r+=cutoff*(src[k].right-r);
        float a=l*dry,b=r*dry;
        for (int i=0;i<EchoControls::PATHS;++i) {
            Tap &tap=current[i];
            const Tap &goal=target[i];
            // Fractional moving read head for a continuous path. For a
            // discontinuous change (e.g. behind a corner) crossfade between
            // delay times instead of pitch-bending all of the old tail.
            const float distance=goal.delay-tap.delay;
            const bool jump=std::abs(distance)>.009f*rate;
            if (jump && (std::abs(tap.left)+std::abs(tap.right))<.004f) tap.delay=goal.delay;
            if (!jump) tap.delay+=std::clamp(distance*slew,-.024f,.024f);
            tap.damping+=slew*(goal.damping-tap.damping);
            tap.left+=slew*((jump?0.f:goal.left)-tap.left);
            tap.right+=slew*((jump?0.f:goal.right)-tap.right);
            int steps=int(tap.delay);
            float alpha=tap.delay-float(steps);
            const int where=cursor-steps;
            const float x=history[where&MASK];
            const float y=history[(where-1)&MASK];
            tap.pole+=tap.damping*(x+(y-x)*alpha-tap.pole);
            a+=tap.pole*tap.left;
            b+=tap.pole*tap.right;
        }
        dst[k].left=a;
        dst[k].right=b;
        cursor=(cursor+1)&MASK;
    }
}
}
