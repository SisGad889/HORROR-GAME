extends RefCounted
## Only the skin's R8 display texture lives on the GPU. Each changed
## texel has one final byte, regardless of overlapping injuries or ticks.
const SOURCE:="""
#version 450
layout(local_size_x=128,local_size_y=1,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly restrict buffer Packet {
    uint count;
    uint words[];
} src;
layout(set=0,binding=1,r8) uniform restrict writeonly image2D target;

void main() {
    uint i=gl_GlobalInvocationID.x;
    if (i>=src.count) return;
    uint word=src.words[i];
    uint j=word&0x00ffffffu;
    uint n=uint(imageSize(target).x);
    imageStore(target,ivec2(j%n,j/n),vec4(unpackUnorm4x8(word).w,0.0,0.0,1.0));
}
"""
enum State { BUILDING, READY, FAILED, STOPPED }
var state:=State.BUILDING
var tex:=Texture2DRD.new()
var rd:RenderingDevice
var glsl:=RID()
var pipeline:=RID()
var destination:=RID()
var buffers:Array[RID]=[RID(),RID(),RID()]
var descriptors:Array[RID]=[RID(),RID(),RID()]
var capacities:Array[int]=[0,0,0]
var slot:=0
var size:=0
var ok:=false


func setup(width:int) -> void:
    size=width
    # Hold a strong reference across both queued setup and queued teardown.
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
    format.texture_type=RenderingDevice.TEXTURE_TYPE_2D
    format.format=RenderingDevice.DATA_FORMAT_R8_UNORM
    format.width=size
    format.height=size
    format.usage_bits=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
    if not rd.texture_is_format_supported_for_usage(format.format,format.usage_bits):return
    var src:=RDShaderSource.new()
    src.source_compute=SOURCE
    var code:=rd.shader_compile_spirv_from_source(src)
    if not code.compile_error_compute.is_empty():
        push_warning(code.compile_error_compute)
        return
    glsl=rd.shader_create_from_spirv(code)
    if not glsl.is_valid():return
    pipeline=rd.compute_pipeline_create(glsl)
    if not pipeline.is_valid():return
    destination=rd.texture_create(format,RDTextureView.new())
    if not destination.is_valid():return
    if rd.texture_clear(destination,Color.BLACK,0,1,0,1)!=OK:return
    for i in buffers.size():
        if not _reserve(i,65536):return
    tex.texture_rd_rid=destination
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
    slot=(slot+1)%buffers.size()
    if not _reserve(slot,packet.size()) or rd.buffer_update(buffers[slot],0,packet.size(),packet)!=OK:
        ok=false
        _publish.call_deferred(false)
        return
    var commands:=rd.compute_list_begin()
    rd.compute_list_bind_compute_pipeline(commands,pipeline)
    rd.compute_list_bind_uniform_set(commands,descriptors[slot],0)
    rd.compute_list_dispatch(commands,(packet.decode_u32(0)+127)>>7,1,1)
    rd.compute_list_end()


func stop() -> void:
    if state==State.STOPPED:return
    state=State.STOPPED
    RenderingServer.call_on_render_thread(_stop.bind(self))


static func _stop(owner:RefCounted) -> void:
    owner._release()


func _release() -> void:
    ok=false
    if not rd:return
    if tex.texture_rd_rid.is_valid():tex.texture_rd_rid=RID()
    for rid in buffers:
        if rid.is_valid():rd.free_rid(rid)
    if pipeline.is_valid():rd.free_rid(pipeline)
    if glsl.is_valid():rd.free_rid(glsl)
    if destination.is_valid():rd.free_rid(destination)
