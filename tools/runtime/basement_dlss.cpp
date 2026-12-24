// Basement — Linux Vulkan renderer integration for the Godot 4.8 export template.
// The NVIDIA SDK is a separate dependency under its own license.
#include "basement_dlss.h"
#include "basement_taa.h"

#include "core/config/engine.h"
#include "core/io/dir_access.h"
#include "core/io/file_access.h"
#include "core/object/class_db.h"
#include "core/os/os.h"
#include "drivers/vulkan/rendering_device_driver_vulkan.h"
#include "servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.h"
#include "servers/rendering/rendering_device.h"

#include <atomic>
#include <deque>
#include <list>
#include <mutex>
#include <string>

#include "thirdparty/ngx/nvsdk_ngx_helpers_vk.h"
#include "thirdparty/ngx/nvsdk_ngx_helpers.h"

namespace {
constexpr const char *PROJECT_GUID = "d2670a2d-1ad8-41a9-a77b-eb932153fcdb";
constexpr const char *ENGINE_VERSION = "Godot 4.8";
using Quality = NVSDK_NGX_PerfQuality_Value;
constexpr Quality MODES[] = {
	NVSDK_NGX_PerfQuality_Value_MaxQuality,
	NVSDK_NGX_PerfQuality_Value_Balanced,
	NVSDK_NGX_PerfQuality_Value_MaxPerf
};

struct Request {
	int mode = 0;
	int transformer = 0;
	bool stabilize = true;
	Vector2i target;
	Vector2i internal;
	uint64_t serial = 0;
};

struct History {
	NVSDK_NGX_Handle *handle = nullptr;
	uint64_t last_used = 0;
	Request request;
	RID source;
};

struct Dispatch {
	Request request;
	Vector2 jitter;
	float milliseconds;
	RID source;
	NVSDK_NGX_Resource_VK images[4];
};

// Only one scene viewport uses temporal reconstruction. The HUD is drawn afterwards.
struct Backend {
	std::atomic<bool> available{ false };
	std::atomic<int> selected{ 0 };
	std::atomic<int64_t> evaluated{ 0 };
	std::mutex config;
	Request request;
	String status;
	bool trace = false;
	bool started = false;
	VkDevice device = VK_NULL_HANDLE;
	NVSDK_NGX_Parameter *caps = nullptr;
	NVSDK_NGX_Parameter *params = nullptr;
	std::wstring folder;
	std::wstring data;
	const wchar_t *paths[1]{};
	NVSDK_NGX_FeatureCommonInfo common{};

	// Only the render thread touches this section. No GPU wait on a mode change.
	uint64_t frame = 0;
	std::list<History> histories;
	std::deque<Dispatch> dispatches;

	void fail(const String &p_stage, uint32_t p_error = 0) {
		std::lock_guard<std::mutex> guard(config);
		status = p_stage + (p_error ? " (0x" + String::num_uint64(p_error, 16) + ")" : String());
		available.store(false);
		selected.store(0);
		if (trace || evaluated.load() > 0) {
			print_line("DLSS SR unavailable: ", status);
		}
	}
};

Backend backend;
BasementStabilizer *stabilizer = nullptr;

std::wstring wide_path(const String &p_path) {
	static_assert(sizeof(wchar_t) == 4);
	std::wstring out;
	out.reserve(p_path.length());
	for (int i = 0; i < p_path.length(); i++) {
		out.push_back(wchar_t(p_path[i]));
	}
	return out;
}

void NVSDK_CONV ngx_log(const char *p_msg, NVSDK_NGX_Logging_Level, NVSDK_NGX_Feature) {
	if (backend.trace && p_msg) {
		print_line("NGX ", String::utf8(p_msg).strip_edges());
	}
}

NVSDK_NGX_Resource_VK image(RD *p_rd, RID p_rid, Vector2i p_size, bool p_depth, bool p_output) {
	auto view = (VkImageView)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE_VIEW, p_rid);
	auto handle = (VkImage)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE, p_rid);
	auto format = (VkFormat)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_TEXTURE_DATA_FORMAT, p_rid);
	VkImageSubresourceRange range{};
	range.aspectMask = p_depth ? VK_IMAGE_ASPECT_DEPTH_BIT : VK_IMAGE_ASPECT_COLOR_BIT;
	range.layerCount = 1;
	range.levelCount = 1;
	return NVSDK_NGX_Create_ImageView_Resource_VK(view, handle, range, format, p_size.x, p_size.y, p_output);
}

// The graph has already scheduled the output when NGX can fail. Fill that
// one frame from the scene and let the next frame restore the native mode.
void emergency_blit(VkCommandBuffer p_cmd, Dispatch &p_job) {
	VkImageMemoryBarrier barriers[2]{};
	for (int i = 0; i != 2; ++i) {
		auto &b = barriers[i];
		const auto &info = p_job.images[i * 3].Resource.ImageViewInfo;
		b.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER;
		b.srcQueueFamilyIndex = b.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
		b.image = info.Image;
		b.subresourceRange = info.SubresourceRange;
		b.oldLayout = i ? VK_IMAGE_LAYOUT_GENERAL : VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
		b.newLayout = i ? VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL : VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
		b.srcAccessMask = VK_ACCESS_MEMORY_READ_BIT | VK_ACCESS_MEMORY_WRITE_BIT;
		b.dstAccessMask = i ? VK_ACCESS_TRANSFER_WRITE_BIT : VK_ACCESS_TRANSFER_READ_BIT;
	}
	vkCmdPipelineBarrier(p_cmd, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, nullptr, 0, nullptr, 2, barriers);
	VkImageBlit blit{};
	blit.srcSubresource = blit.dstSubresource = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1 };
	blit.srcOffsets[1] = { p_job.request.internal.x, p_job.request.internal.y, 1 };
	blit.dstOffsets[1] = { p_job.request.target.x, p_job.request.target.y, 1 };
	vkCmdBlitImage(p_cmd, barriers[0].image, barriers[0].newLayout, barriers[1].image, barriers[1].newLayout, 1, &blit, VK_FILTER_LINEAR);
	for (auto &b : barriers) {
		std::swap(b.oldLayout, b.newLayout);
		std::swap(b.srcAccessMask, b.dstAccessMask);
	}
	vkCmdPipelineBarrier(p_cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0, 0, nullptr, 0, nullptr, 2, barriers);
}

void evaluate(RDD *, RDD::CommandBufferID p_cmd, void *p_data) {
	Dispatch &job = *static_cast<Dispatch *>(p_data);
	const Request &r = job.request;
	VkCommandBuffer cmd = RenderingDeviceDriverVulkan::temporal_command_buffer(p_cmd);
	History *history = nullptr;
	for (auto &h : backend.histories) {
		if (h.request.mode == r.mode && h.request.transformer == r.transformer && h.request.target == r.target && h.request.internal == r.internal) {
			history = &h;
			break;
		}
	}

	if (!history) {
		NVSDK_NGX_DLSS_Create_Params creation{};
		creation.Feature.InWidth = r.internal.x;
		creation.Feature.InHeight = r.internal.y;
		creation.Feature.InTargetWidth = r.target.x;
		creation.Feature.InTargetHeight = r.target.y;
		creation.Feature.InPerfQualityValue = MODES[r.mode - 1];
		// HDR linear scene, reversed Z and unjittered, low-resolution UV motion.
		creation.InFeatureCreateFlags = NVSDK_NGX_DLSS_Feature_Flags_IsHDR |
				NVSDK_NGX_DLSS_Feature_Flags_MVLowRes |
				NVSDK_NGX_DLSS_Feature_Flags_DepthInverted |
				NVSDK_NGX_DLSS_Feature_Flags_AutoExposure;
		const unsigned int hint = r.transformer == 1 ? NVSDK_NGX_DLSS_Hint_Render_Preset_M :
				(r.transformer == 2 ? NVSDK_NGX_DLSS_Hint_Render_Preset_K : NVSDK_NGX_DLSS_Hint_Render_Preset_Default);
		backend.params->Set(NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Quality, hint);
		backend.params->Set(NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Balanced, hint);
		backend.params->Set(NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Performance, hint);
		NVSDK_NGX_Handle *handle = nullptr;
		auto result = NGX_VULKAN_CREATE_DLSS_EXT1(backend.device, cmd, 1, 1, &handle, backend.params, &creation);
		if (NVSDK_NGX_FAILED(result) || !handle) {
			backend.fail("NGX CreateFeature", result);
			emergency_blit(cmd, job);
			return;
		}
		history = &backend.histories.emplace_back();
		history->handle = handle;
		print_line("DLSS SR Vulkan: ", r.internal, " -> ", r.target, " mode=", r.mode, " preset hint=", hint);
	}

	NVSDK_NGX_VK_DLSS_Eval_Params params{};
	params.Feature.pInColor = &job.images[0];
	params.pInDepth = &job.images[1];
	params.pInMotionVectors = &job.images[2];
	params.Feature.pInOutput = &job.images[3];
	params.InRenderSubrectDimensions.Width = r.internal.x;
	params.InRenderSubrectDimensions.Height = r.internal.y;
	params.InJitterOffsetX = job.jitter.x;
	params.InJitterOffsetY = job.jitter.y;
	params.InMVScaleX = r.internal.x;
	params.InMVScaleY = r.internal.y;
	params.InFrameTimeDeltaInMsec = job.milliseconds;
	params.InPreExposure = 1.0f;
	params.InExposureScale = 1.0f;
	params.InReset = history->last_used + 1 != backend.frame || history->request.serial != r.serial || history->source != job.source;
	history->last_used = backend.frame;
	history->request = r;
	history->source = job.source;
	auto result = NGX_VULKAN_EVALUATE_DLSS_EXT(cmd, history->handle, backend.params, &params);
	if (NVSDK_NGX_FAILED(result)) {
		backend.fail("NGX EvaluateFeature", result);
		emergency_blit(cmd, job);
		return;
	}
	if (backend.evaluated.fetch_add(1) == 0) {
		print_line("DLSS SR Vulkan: NGX EvaluateFeature OK");
	}
}
} // namespace

class BasementDLSS : public Object {
	GDCLASS(BasementDLSS, Object);
protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("is_available"), &BasementDLSS::is_available);
		ClassDB::bind_method(D_METHOD("get_status"), &BasementDLSS::get_status);
		ClassDB::bind_method(D_METHOD("get_evaluated_frames"), &BasementDLSS::get_evaluated_frames);
		ClassDB::bind_method(D_METHOD("set_quality", "mode", "size"), &BasementDLSS::set_quality);
		ClassDB::bind_method(D_METHOD("set_transformer", "model"), &BasementDLSS::set_transformer);
		ClassDB::bind_method(D_METHOD("set_stabilization", "enabled"), &BasementDLSS::set_stabilization);
		ClassDB::bind_method(D_METHOD("reset_history"), &BasementDLSS::reset_history);
	}

public:
	bool is_available() const { return backend.available.load(); }
	int64_t get_evaluated_frames() const { return backend.evaluated.load(); }
	String get_status() const {
		std::lock_guard<std::mutex> guard(backend.config);
		return backend.status.is_empty() ? String("Vulkan Forward+ required") : backend.status;
	}
	void reset_history() {
		std::lock_guard<std::mutex> guard(backend.config);
		backend.request.serial++;
	}
	void set_transformer(int p_model) {
		std::lock_guard<std::mutex> guard(backend.config);
		if (p_model >= 0 && p_model <= 2 && p_model != backend.request.transformer) {
			backend.request.transformer = p_model;
			backend.request.serial++;
		}
	}
	void set_stabilization(bool p_enabled) {
		std::lock_guard<std::mutex> guard(backend.config);
		if (backend.request.stabilize != p_enabled) {
			backend.request.stabilize = p_enabled;
			backend.request.serial++;
		}
	}
	float set_quality(int p_mode, Vector2i p_size) {
		std::lock_guard<std::mutex> guard(backend.config);
		auto &request = backend.request;
		if (p_mode <= 0 || p_mode > 3 || !backend.available.load() || p_size.x < 1 || p_size.y < 1) {
			request.mode = 0;
			backend.selected.store(0);
			return 1.0f;
		}
		if (request.mode != p_mode || request.target != p_size) {
			uint32_t w = 0, h = 0, min_w = 0, min_h = 0, max_w = 0, max_h = 0;
			float sharpness = 0;
			auto code = NGX_DLSS_GET_OPTIMAL_SETTINGS(backend.caps, p_size.x, p_size.y, MODES[p_mode - 1],
					&w, &h, &max_w, &max_h, &min_w, &min_h, &sharpness);
			if (NVSDK_NGX_FAILED(code) || !w || !h || w >= uint32_t(p_size.x) || h >= uint32_t(p_size.y)) {
				backend.status = "Unsupported display size";
				request.mode = 0;
				backend.selected.store(0);
				return 1.0f;
			}
			request.mode = p_mode;
			request.target = p_size;
			request.internal = Vector2i(w, h);
			request.serial++;
			backend.status = "NVIDIA DLSS Super Resolution";
			backend.selected.store(p_mode);
		}
		// Viewport truncates after scaling. Round toward the larger ratio so
		// the input dimensions remain within NGX's supported dynamic range.
		return MAX(float(request.internal.x) / p_size.x, float(request.internal.y) / p_size.y) + 0.000001f;
	}
};

namespace BasementTemporal {
void create_stabilizer() {
	if (backend.available.load() && !stabilizer) {
		stabilizer = memnew(BasementStabilizer);
	}
}

void free_stabilizer() {
	if (stabilizer) {
		memdelete(stabilizer);
		stabilizer = nullptr;
	}
}

static BasementDLSS *singleton = nullptr;
void register_type() {
	GDREGISTER_INTERNAL_CLASS(BasementDLSS);
}
void register_singleton() {
	singleton = memnew(BasementDLSS);
	Engine::get_singleton()->add_singleton(Engine::Singleton("BasementDLSS", singleton, "BasementDLSS"));
}
void unregister_singleton() {
	if (singleton) {
		Engine::get_singleton()->remove_singleton("BasementDLSS");
		memdelete(singleton);
		singleton = nullptr;
	}
}

void initialize(RD *p_rd) {
	OS *os = OS::get_singleton();
	backend.trace = os->get_environment("BASEMENT_NGX_LOG") == "1";
	if (os->get_environment("BASEMENT_DISABLE_DLSS") == "1") {
		backend.fail("Disabled via BASEMENT_DISABLE_DLSS");
		return;
	}
	if (p_rd->get_device_api_name().to_lower() != "vulkan" || os->get_current_rendering_method() != "forward_plus") {
		backend.fail("Vulkan Forward+ required");
		return;
	}
	auto instance = (VkInstance)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_TOPMOST_OBJECT);
	auto gpu = (VkPhysicalDevice)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_PHYSICAL_DEVICE);
	backend.device = (VkDevice)p_rd->get_driver_resource(RD::DRIVER_RESOURCE_LOGICAL_DEVICE);
	VkPhysicalDeviceProperties props{};
	vkGetPhysicalDeviceProperties(gpu, &props);
	if (props.vendorID != 0x10de) {
		backend.fail("NVIDIA RTX hardware required");
		return;
	}

	const String folder = os->get_executable_path().get_base_dir();
	if (!FileAccess::exists(folder.path_join("libnvidia-ngx-dlss.so"))) {
		backend.fail("Missing libnvidia-ngx-dlss.so");
		return;
	}
	const String data = os->get_user_data_dir().path_join("ngx");
	if (DirAccess::make_dir_recursive_absolute(data) != OK) {
		backend.fail("NGX data directory unavailable");
		return;
	}
	backend.folder = wide_path(folder);
	backend.data = wide_path(data);
	backend.paths[0] = backend.folder.c_str();
	backend.common.PathListInfo = { backend.paths, 1 };
	backend.common.LoggingInfo.LoggingCallback = ngx_log;
	backend.common.LoggingInfo.MinimumLoggingLevel = backend.trace ? NVSDK_NGX_LOGGING_LEVEL_ON : NVSDK_NGX_LOGGING_LEVEL_OFF;
	backend.common.LoggingInfo.DisableOtherLoggingSinks = true;

	NVSDK_NGX_FeatureDiscoveryInfo discovery{};
	discovery.SDKVersion = NVSDK_NGX_Version_API;
	discovery.FeatureID = NVSDK_NGX_Feature_SuperSampling;
	discovery.Identifier.IdentifierType = NVSDK_NGX_Application_Identifier_Type_Project_Id;
	discovery.Identifier.v.ProjectDesc = { PROJECT_GUID, NVSDK_NGX_ENGINE_TYPE_CUSTOM, ENGINE_VERSION };
	discovery.ApplicationDataPath = backend.data.c_str();
	discovery.FeatureInfo = &backend.common;
	uint32_t count = 0;
	VkExtensionProperties *required = nullptr;
	auto code = NVSDK_NGX_VULKAN_GetFeatureDeviceExtensionRequirements(instance, gpu, &discovery, &count, &required);
	if (NVSDK_NGX_FAILED(code) || (count && !required)) {
		backend.fail("NGX extension query", code);
		return;
	}
	auto *driver = static_cast<RenderingDeviceDriverVulkan *>(p_rd->get_device_driver());
	for (uint32_t i = 0; i < count; ++i) {
		if (!driver->temporal_extension_enabled(required[i].extensionName)) {
			backend.fail("Missing extension " + String::utf8(required[i].extensionName));
			return;
		}
	}

	code = NVSDK_NGX_VULKAN_Init_with_ProjectID(PROJECT_GUID, NVSDK_NGX_ENGINE_TYPE_CUSTOM, ENGINE_VERSION,
			backend.data.c_str(), instance, gpu, backend.device, vkGetInstanceProcAddr, vkGetDeviceProcAddr, &backend.common);
	if (NVSDK_NGX_FAILED(code)) {
		backend.fail("NGX initialization", code);
		return;
	}
	backend.started = true;
	code = NVSDK_NGX_VULKAN_GetCapabilityParameters(&backend.caps);
	int available = 0;
	if (NVSDK_NGX_FAILED(code) || !backend.caps ||
			NVSDK_NGX_FAILED(backend.caps->Get(NVSDK_NGX_Parameter_SuperSampling_Available, &available)) || !available) {
		backend.fail("Super Resolution unsupported by this GPU or driver", code);
		return;
	}
	code = NVSDK_NGX_VULKAN_AllocateParameters(&backend.params);
	if (NVSDK_NGX_FAILED(code) || !backend.params) {
		backend.fail("NGX AllocateParameters", code);
		return;
	}
	backend.status = "NVIDIA DLSS Super Resolution";
	backend.available.store(true);
	print_line("DLSS SR Vulkan: available on ", String::utf8(props.deviceName));
}

void begin_frame(uint64_t p_frame, uint32_t p_queue_depth) {
	if (!backend.started) {
		return;
	}
	backend.frame = p_frame;
	backend.dispatches.clear();
	// RD has already waited for this frame slot. Old features can now be released.
	for (auto it = backend.histories.begin(); it != backend.histories.end();) {
		if (it->last_used + p_queue_depth + 1 < p_frame) {
			NVSDK_NGX_VULKAN_ReleaseFeature(it->handle);
			it = backend.histories.erase(it);
		} else {
			++it;
		}
	}
}

void shutdown() {
	if (!backend.started) {
		return;
	}
	backend.available.store(false);
	backend.selected.store(0);
	for (auto &history : backend.histories) {
		NVSDK_NGX_VULKAN_ReleaseFeature(history.handle);
	}
	backend.histories.clear();
	backend.dispatches.clear();
	if (backend.params) {
		NVSDK_NGX_VULKAN_DestroyParameters(backend.params);
		backend.params = nullptr;
	}
	if (backend.caps) {
		NVSDK_NGX_VULKAN_DestroyParameters(backend.caps);
		backend.caps = nullptr;
	}
	NVSDK_NGX_VULKAN_Shutdown1(backend.device);
	backend.started = false;
	if (backend.evaluated.load()) {
		print_line("DLSS SR Vulkan: evaluated frames=", backend.evaluated.load());
	}
}

bool schedule(RenderSceneBuffersRD *p_buffers, Vector2 p_jitter_ndc, double p_delta) {
	if (!backend.selected.load() || !backend.available.load() || p_buffers->get_view_count() != 1) {
		return false;
	}
	Request request;
	{
		std::lock_guard<std::mutex> guard(backend.config);
		request = backend.request;
	}
	// The resize event can race a frame already recorded by the renderer.
	if (!request.mode || request.target != p_buffers->get_target_size()) {
		return false;
	}
	Vector2i input = p_buffers->get_internal_size();
	if (std::abs(request.internal.x - input.x) > 3 || std::abs(request.internal.y - input.y) > 3) {
		return false;
	}
	request.internal = input;
	RD *rd = RD::get_singleton();
	RID reconstructed = request.stabilize && stabilizer ? stabilizer->target(p_buffers) : RID();
	RD::CallbackResource textures[4] = {
		{ .rid = p_buffers->get_internal_texture(0), .usage = RD::CALLBACK_RESOURCE_USAGE_TEXTURE_SAMPLE },
		{ .rid = p_buffers->get_depth_texture(0), .usage = RD::CALLBACK_RESOURCE_USAGE_TEXTURE_SAMPLE },
		{ .rid = p_buffers->get_velocity_buffer(false, 0), .usage = RD::CALLBACK_RESOURCE_USAGE_TEXTURE_SAMPLE },
		{ .rid = reconstructed.is_valid() ? reconstructed : p_buffers->get_upscaled_texture(0), .usage = RD::CALLBACK_RESOURCE_USAGE_STORAGE_IMAGE_READ_WRITE }
	};
	Dispatch &job = backend.dispatches.emplace_back();
	job.request = request;
	job.jitter = p_jitter_ndc * Vector2(input) * 0.5f;
	job.milliseconds = float(p_delta * 1000.0);
	job.source = textures[0].rid;
	for (int i = 0; i < 4; ++i) {
		job.images[i] = image(rd, textures[i].rid, i == 3 ? request.target : input, i == 1, i == 3);
	}
	rd->draw_command_begin_label("NVIDIA DLSS Super Resolution");
	auto err = rd->driver_callback_add(&evaluate, &job, VectorView<RD::CallbackResource>(textures, 4));
	rd->draw_command_end_label();
	if (err != OK) {
		backend.fail("Unable to enqueue DLSS");
		return false;
	}
	if (reconstructed.is_valid()) {
		stabilizer->resolve(p_buffers, reconstructed, backend.frame, request.serial, job.jitter, p_delta);
	}
	return true;
}
} // namespace BasementTemporal
