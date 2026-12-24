#pragma once

#include "core/math/vector2.h"

class RenderSceneBuffersRD;
class RenderingDevice;

namespace BasementTemporal {
void register_type();
void register_singleton();
void unregister_singleton();
void initialize(RenderingDevice *p_rd);
void create_stabilizer();
void free_stabilizer();
void begin_frame(uint64_t p_frame, uint32_t p_queue_depth);
void shutdown();
bool schedule(RenderSceneBuffersRD *p_buffers, Vector2 p_jitter_ndc, double p_delta);
} // namespace BasementTemporal
