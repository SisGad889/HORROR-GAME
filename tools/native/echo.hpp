#pragma once
#include <godot_cpp/classes/audio_effect.hpp>
#include <godot_cpp/classes/audio_effect_instance.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <memory>
#include <array>
#include <atomic>

namespace viscera {
using namespace godot;

// Only controls cross threads. No allocation, locks, scene queries or
// destruction in the audio callback.
struct EchoControls {
    static constexpr int PATHS=12;
    struct Tap {
        std::atomic<float> seconds{.01f},left{0},right{0},damping{.5f};
    };
    std::array<Tap,PATHS> target;
    std::atomic<float> direct{1},filter{1};
    std::atomic<uint32_t> calls{0};
};

class CorridorProcessor : public AudioEffectInstance {
    GDCLASS(CorridorProcessor,AudioEffectInstance)
    static constexpr int MASK=32767;
    struct Tap {
        float delay=0, left=0, right=0, damping=1, pole=0;
    };
    std::array<Tap,EchoControls::PATHS> current;
    std::array<float,MASK+1> history{};
    int cursor=0;
    float l=0,r=0,dry=1,cutoff=1;
    bool initial=true;
protected:
    static void _bind_methods() {}
public:
    float rate=44100;
    std::shared_ptr<EchoControls> params;
    void _process(const AudioFrame *src,AudioFrame *dst,int32_t count) override;
};

class CorridorEcho : public AudioEffect {
    GDCLASS(CorridorEcho,AudioEffect)
    std::shared_ptr<EchoControls> settings=std::make_shared<EchoControls>();
protected:
    static void _bind_methods();
public:
    Ref<AudioEffectInstance> _instantiate() override;
    void set_paths(const PackedVector4Array &paths,float direct,float cutoff);
    int processed() const { return int(settings->calls.load(std::memory_order_relaxed)); }
};
}
