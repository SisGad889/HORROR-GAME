#pragma once

#include "servers/rendering/renderer_rd/shaders/effects/basement_taa.glsl.gen.h"
#include "servers/rendering/renderer_rd/storage_rd/material_storage.h"
#include "servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.h"
#include "servers/rendering/renderer_rd/uniform_set_cache_rd.h"

// The regular TAA resolver owns the native path. With NGX, apply only a
// short reprojected history to the final resolution before bloom and HUD.
class BasementStabilizer {
    BasementTaaShaderRD program;
    RID version;
    RID pipeline;
    RID source;
    uint64_t frame = 0;
    uint64_t serial = 0;

public:
    BasementStabilizer() {
        Vector<String> modes;
        modes.push_back("");
        program.initialize(modes);
        version = program.version_create();
        pipeline = RD::get_singleton()->compute_pipeline_create(program.version_get_shader(version, 0));
    }
    ~BasementStabilizer() {
        program.version_free(version);
    }

    RID target(RenderSceneBuffersRD *p_view) {
        if (pipeline.is_null() || p_view->get_base_data_format() != RD::DATA_FORMAT_R16G16B16A16_SFLOAT) {
            return RID();
        }
        const StringName context = SNAME("basement_taa");
        const uint32_t flags = RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_STORAGE_BIT;
        if (!p_view->has_texture(context, SNAME("result"))) {
            const Size2i size = p_view->get_target_size();
            for (const StringName &slot : {SNAME("even"), SNAME("odd"), SNAME("result")}) {
                p_view->create_texture(context, slot, p_view->get_base_data_format(), flags | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT, RD::TEXTURE_SAMPLES_1, size);
            }
        }
        return p_view->get_texture_slice(context, SNAME("result"), 0, 0);
    }

    void resolve(RenderSceneBuffersRD *p_view, RID p_input, uint64_t p_frame, uint64_t p_serial, const Vector2 &p_jitter, double p_delta) {
        RD *rd = RD::get_singleton();
        const bool reset = frame + 1 != p_frame || source != p_input || serial != p_serial || p_delta > 0.125;
        frame = p_frame;
        serial = p_serial;
        source = p_input;
        const Size2i size = p_view->get_target_size();
        struct Push {
            float x, y, weight, reset;
        } push = { float(p_jitter.x), float(p_jitter.y),
            float(CLAMP(Math::exp(-MAX(0.0, p_delta) * 24.0), 0.18, 0.73)), reset ? 1.f : 0.f };
        const StringName context = SNAME("basement_taa");
        RID prev = p_view->get_texture_slice(context, (frame & 1) ? SNAME("even") : SNAME("odd"), 0, 0);
        RID next = p_view->get_texture_slice(context, (frame & 1) ? SNAME("odd") : SNAME("even"), 0, 0);
        auto *materials = RendererRD::MaterialStorage::get_singleton();
        RID nearest = materials->sampler_rd_get_default(RSE::CANVAS_ITEM_TEXTURE_FILTER_NEAREST, RSE::CANVAS_ITEM_TEXTURE_REPEAT_DISABLED);
        RID linear = materials->sampler_rd_get_default(RSE::CANVAS_ITEM_TEXTURE_FILTER_LINEAR, RSE::CANVAS_ITEM_TEXTURE_REPEAT_DISABLED);
        RD::Uniform input(RD::UNIFORM_TYPE_IMAGE, 0, {p_input});
        RD::Uniform depth(RD::UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, {nearest, p_view->get_depth_texture(0)});
        RD::Uniform motion(RD::UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, {nearest, p_view->get_velocity_buffer(false, 0)});
        RD::Uniform old(RD::UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, {linear, prev});
        RD::Uniform history(RD::UNIFORM_TYPE_IMAGE, 4, {next});
        RD::Uniform output(RD::UNIFORM_TYPE_IMAGE, 5, {p_view->get_upscaled_texture(0)});
        RID set = UniformSetCacheRD::get_singleton()->get_cache(program.version_get_shader(version, 0), 0, input, depth, motion, old, history, output);
        rd->draw_command_begin_label("TAA after DLSS");
        RD::ComputeListID list = rd->compute_list_begin();
        rd->compute_list_bind_compute_pipeline(list, pipeline);
        rd->compute_list_bind_uniform_set(list, set, 0);
        rd->compute_list_set_push_constant(list, &push, sizeof(push));
        rd->compute_list_dispatch_threads(list, size.x, size.y, 1);
        rd->compute_list_end();
        rd->draw_command_end_label();
    }
};

