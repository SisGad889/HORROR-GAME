extends RefCounted
## The authoritative solver, including soak and contact, stays on the CPU.
## Scatter only presentation data. The texture survives across all frames.
const SOURCE:="""
#version 450
layout(local_size_x=64,local_size_y=1,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly restrict buffer Packet {
    uint count;
    uint clears;
    uint slots;
    uint touched;
    uint data[];
} src;
layout(set=0,binding=1,rg8) uniform restrict writeonly image2DArray target;
layout(push_constant,std430) uniform Push { uint reset; uint size; uint pages; uint unused; } mode;

void main() {
    uint i=gl_GlobalInvocationID.x;
    uint layer_area=mode.size*mode.size;
    if (mode.reset!=0u) {
        if (i>=src.clears*layer_area) return;
        uint j=i%layer_area;
        imageStore(target,ivec3(j%mode.size,j/mode.size,src.data[i/layer_area]),vec4(0.0));
    } else {
        if (i>=src.count) return;
        uint base=mode.pages+65u*gl_WorkGroupID.x;
        uint word=src.data[base+gl_LocalInvocationID.x+1u];
        uint j=word&65535u;
        if (j>=layer_area) return;
        vec2 wet=unpackUnorm4x8(word).zw;
        imageStore(target,ivec3(j%mode.size,j/mode.size,src.data[base]),vec4(wet,0.0,1.0));
    }
}
"""
enum State { BUILDING, READY, FAILED, STOPPED }
var state:=State.BUILDING
var tex:=Texture2DArrayRD.new()
var rd:RenderingDevice
var glsl:=RID()
var pipeline:=RID()
var destination:=RID()
var buffers:Array[RID]=[RID(),RID(),RID()]
var descriptors:Array[RID]=[RID(),RID(),RID()]
var capacities:Array[int]=[0,0,0]
var slot:=0
var limit:=0
var size:=0
var update:=PackedByteArray()
var reset:=PackedByteArray()
var ok:=false


func setup(source:BloodField) -> void:
    size=source.page_size()
    limit=source.page_limit()
    reset=PackedInt32Array([1,size,limit,0]).to_byte_array()
    update=PackedInt32Array([0,size,limit,0]).to_byte_array()
    # Bound references keep all RD resources alive until the queued command
    # runs, including a restart or an exit while the pipeline is being built.
    RenderingServer.call_on_render_thread(_start.bind(self))


static func _start(owner:RefCounted) -> void:
    owner._create()
    owner._publish.call_deferred(owner.ok)


func _publish(valid:bool) -> void:
    if state!=State.STOPPED:state=State.READY if valid else State.FAILED


func _create() -> void:
    rd=RenderingServer.get_rendering_device()
    if not rd:return
    var format:=RDTextureFormat.new()
    format.texture_type=RenderingDevice.TEXTURE_TYPE_2D_ARRAY
    format.format=RenderingDevice.DATA_FORMAT_R8G8_UNORM
    format.width=size
    format.height=size
    format.array_layers=limit
    format.usage_bits=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
    if not rd.texture_is_format_supported_for_usage(format.format,format.usage_bits):return
    var src:=RDShaderSource.new()
    src.source_compute=SOURCE
    var code:=rd.shader_compile_spirv_from_source(src)
    if not code.compile_error_compute.is_empty():
        push_error(code.compile_error_compute)
        return
    glsl=rd.shader_create_from_spirv(code)
    if not glsl.is_valid():return
    pipeline=rd.compute_pipeline_create(glsl)
    if not pipeline.is_valid():return
    destination=rd.texture_create(format,RDTextureView.new())
    if not destination.is_valid():return
    tex.texture_rd_rid=destination
    for i in buffers.size():
        if not _reserve(i,1048576):return
    ok=true


func _reserve(i:int,amount:int) -> bool:
    if amount<=capacities[i]:return true
    if buffers[i].is_valid():rd.free_rid(buffers[i])
    capacities[i]=nearest_po2(amount)
    buffers[i]=rd.storage_buffer_create(capacities[i])
    if not buffers[i].is_valid():return false
    var src:=RDUniform.new()
    src.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
    src.binding=0
    src.add_id(buffers[i])
    var dst:=RDUniform.new()
    dst.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
    dst.binding=1
    dst.add_id(destination)
    descriptors[i]=rd.uniform_set_create([src,dst],glsl,0)
    return descriptors[i].is_valid()


func execute(packet:PackedByteArray) -> void:
    if not packet.is_empty():RenderingServer.call_on_render_thread(_dispatch.bind(packet))


func _dispatch(packet:PackedByteArray) -> void:
    if not ok:return
    # The first four words are the occupied lanes, resets, allocated
    # layers and touched layers. Followed by IDs and groups of 64 writes.
    var count:=packet.decode_u32(0)
    var clears:=packet.decode_u32(4)*size*size
    slot=(slot+1)%buffers.size()
    if not _reserve(slot,packet.size()) or rd.buffer_update(buffers[slot],0,packet.size(),packet)!=OK:
        ok=false
        _publish.call_deferred(false)
        return
    var commands:=rd.compute_list_begin()
    rd.compute_list_bind_compute_pipeline(commands,pipeline)
    rd.compute_list_bind_uniform_set(commands,descriptors[slot],0)
    if clears:
        rd.compute_list_set_push_constant(commands,reset,16)
        rd.compute_list_dispatch(commands,(clears+63)>>6,1,1)
        rd.compute_list_add_barrier(commands)
    if count:
        rd.compute_list_set_push_constant(commands,update,16)
        rd.compute_list_dispatch(commands,(count+63)>>6,1,1)
    rd.compute_list_end()


func stop() -> void:
    if state==State.STOPPED:return
    state=State.STOPPED
    RenderingServer.call_on_render_thread(_stop.bind(self))


static func _stop(owner:RefCounted) -> void:
    owner._release()


func _release() -> void:
    ok=false
    if destination.is_valid():tex.texture_rd_rid=RID()
    if not rd:return
    for rid in buffers:
        if rid.is_valid():rd.free_rid(rid)
    if pipeline.is_valid():rd.free_rid(pipeline)
    if glsl.is_valid():rd.free_rid(glsl)
    if destination.is_valid():rd.free_rid(destination)

