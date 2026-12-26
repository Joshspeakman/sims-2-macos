/* Real GPU regression for D3D relative constants, using synthetic bytecode. */
#import <Metal/Metal.h>
#include "mojoshader.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>

/* expp's four components in vs_1_1 (2^floor, fraction, 2^x, 1), whole and one at a time, and vs_2_0's plain 2^x */
static void expp_components(void)
{
    id<MTLDevice> dev=MTLCreateSystemDefaultDevice(); if (!dev) return;
    static const float in[]={2.75f,-1.25f,0.f,5.f}; id<MTLCommandQueue> q=[dev newCommandQueue];
    for (int vs2=0;vs2<2;vs2++) for (int whole=0;whole<2;whole++) {
        uint32_t code[48]; int n=0, ins=vs2?0x02000000:0;
        #define W(v) code[n++]=(uint32_t)(v)
        W(vs2?0xfffe0200:0xfffe0101); W(ins|0x1f); W(0x80000000); W(0x900f0000);       // dcl_position v0
        W(ins|1); W(0xc00f0000); W(0x90e40000);                                        // mov oPos,v0
        if (whole) { W(ins|0x4e); W(0x800f0000); W(0x90ff0000); }                      // expp r0,v0.w
        else for (int k=0;k<4;k++) { W(ins|0x4e); W(0x80000000|0x10000u<<k); W(0x90ff0000); }
        W(ins|1); W(0xe00f0000); W(0x80e40000); W(0xffff);                             // mov oT0,r0
        #undef W
        const MOJOSHADER_parseData *pd=MOJOSHADER_parse("metal","fixture",(const unsigned char *)code,(unsigned)n*4,0,0,0,0,0,0,0);
        for (int i=0;i<pd->error_count;i++) fprintf(stderr,"%s\n",pd->errors[i].error);
        assert(pd->error_count==0);
        /* the input is the position's w, so the point is put in the middle of the target afterwards */
        NSString *src=[[NSString stringWithUTF8String:pd->output] stringByAppendingString:
            @"\nfragment float4 color(fixture_Output i [[stage_in]]) { return i.oT0; }\n"];
        src=[src stringByReplacingOccurrencesOfString:@"\treturn output;" withString:@"\toutput.oPos = float4(0,0,0,1); output.psize = 1; return output;"];
        src=[src stringByReplacingOccurrencesOfString:@"struct fixture_Output\n{" withString:@"struct fixture_Output\n{\n\tfloat psize [[point_size]];"];
        NSError *err=nil; id<MTLLibrary> lib=[dev newLibraryWithSource:src options:nil error:&err]; if (!lib) NSLog(@"%@\n%@",err,src); assert(lib);
        MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new]; d.vertexFunction=[lib newFunctionWithName:@"fixture"]; d.fragmentFunction=[lib newFunctionWithName:@"color"];
        d.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA32Float; d.inputPrimitiveTopology=MTLPrimitiveTopologyClassPoint;
        MTLVertexDescriptor *vd=[MTLVertexDescriptor vertexDescriptor]; vd.attributes[0].format=MTLVertexFormatFloat4; vd.attributes[0].bufferIndex=1; vd.layouts[1].stride=16; d.vertexDescriptor=vd;
        id<MTLRenderPipelineState> ps=[dev newRenderPipelineStateWithDescriptor:d error:&err]; if (!ps) NSLog(@"%@",err); assert(ps);
        MTLTextureDescriptor *td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:1 height:1 mipmapped:NO]; td.storageMode=MTLStorageModeShared; td.usage=MTLTextureUsageRenderTarget;
        id<MTLTexture> target=[dev newTextureWithDescriptor:td];
        for (unsigned a=0;a<sizeof in/sizeof *in;a++) {
            float v[4]={0,0,0,in[a]}, zero[64]={0}, got[4], x=in[a], e=exp2f(x), want[4]={vs2?e:exp2f(floorf(x)),vs2?e:x-floorf(x),e,vs2?e:1};
            MTLRenderPassDescriptor *rp=[MTLRenderPassDescriptor renderPassDescriptor]; rp.colorAttachments[0].texture=target; rp.colorAttachments[0].loadAction=MTLLoadActionClear; rp.colorAttachments[0].storeAction=MTLStoreActionStore;
            id<MTLCommandBuffer> cb=[q commandBuffer]; id<MTLRenderCommandEncoder> e2=[cb renderCommandEncoderWithDescriptor:rp];
            [e2 setRenderPipelineState:ps]; [e2 setVertexBytes:zero length:sizeof zero atIndex:0]; [e2 setVertexBytes:v length:sizeof v atIndex:1]; [e2 drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:1]; [e2 endEncoding];
            [cb commit]; [cb waitUntilCompleted]; [target getBytes:got bytesPerRow:16 fromRegion:MTLRegionMake2D(0,0,1,1) mipmapLevel:0];
            for (int c=0;c<4;c++) { if (fabsf(got[c]-want[c])>1e-3f*(1+want[c])) fprintf(stderr,"expp vs_%s whole %d of %g component %d: %g, not %g\n",vs2?"2_0":"1_1",whole,x,c,got[c],want[c]); assert(fabsf(got[c]-want[c])<=1e-3f*(1+want[c])); }
        }
        MOJOSHADER_freeParseData(pd);
    }
    puts("Metal: expp's components in vs_1_1 and vs_2_0 passed");
}

static void relative_constants(id<MTLDevice> dev, int ctab)
{
    const uint32_t code[] = {
        0xfffe0200,                         // vs_2_0
        0x0009fffe, 0x42415443,             // empty CTAB comment
        28, 28, 0xfffe0200, 0, 28, 0, 28, 0,
        0x0200001f, 0x80000000, 0x900f0000, // dcl_position v0
        0x0200001f, 0x80000005, 0x900f0001, // dcl_texcoord v1
        0x05000051, 0xa00f003c, 0x3f800000, 0x40000000, 0x40400000, 0x40800000, // def c60,1,2,3,4
        0x05000051, 0xa00f003d, 0x40a00000, 0x40c00000, 0x40e00000, 0x41000000, // def c61,5,6,7,8
        0x0200002e, 0xb00f0000, 0x90e40001, // mova a0,v1
        0x02000001, 0xc00f0000, 0x90e40000, // mov oPos,v0
        0x03000001, 0xe00f0000, 0xa0e42038, 0xb0000000, // mov oT0,c56[a0.x]
        0x03000001, 0xe00f0001, 0xa0e4203c, 0xb0000000, // mov oT1,c60[a0.x] (DEF array base)
        0x0000ffff
    };
    uint32_t stripped[sizeof code / 4]; stripped[0]=code[0];
    memcpy(stripped+1,code+11,sizeof code-11*4);
    const MOJOSHADER_parseData *pd=MOJOSHADER_parse("metal","fixture",
        (const unsigned char *)(ctab?code:stripped), (unsigned)(sizeof code-(ctab?0:40)),0,0,0,0,0,0,0);
    for (int i=0;i<pd->error_count;i++) fprintf(stderr,"%s\n",pd->errors[i].error);
    assert(pd->error_count==0);
    NSString *source=[NSString stringWithUTF8String:pd->output];
    source=[source stringByAppendingString:@"\nfragment float4 color(fixture_Output i [[stage_in]], constant uint &which [[buffer(0)]]) { return which ? i.oT1 : i.oT0; }\n"];
    NSError *err=nil;
    id<MTLLibrary> lib=[dev newLibraryWithSource:source options:nil error:&err];
    if (!lib) NSLog(@"%@\n%@",err,source); assert(lib);
    MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new];
    d.vertexFunction=[lib newFunctionWithName:@"fixture"]; d.fragmentFunction=[lib newFunctionWithName:@"color"];
    d.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA32Float;
    MTLVertexDescriptor *vd=[MTLVertexDescriptor vertexDescriptor];
    for (int i=0;i<2;i++) { vd.attributes[i].format=MTLVertexFormatFloat4; vd.attributes[i].offset=i*16; vd.attributes[i].bufferIndex=1; }
    vd.layouts[1].stride=32; d.vertexDescriptor=vd;
    id<MTLRenderPipelineState> ps=[dev newRenderPipelineStateWithDescriptor:d error:&err];
    if (!ps) NSLog(@"%@",err); assert(ps);
    float globals[256][4], packed[2048][4];
    for (int i=0;i<256;i++) for(int j=0;j<4;j++) globals[i][j]=1000+i*4+j;
    // Poison surrounding storage: an unchecked index must not silently appear correct.
    for (int i=0;i<2048;i++) for(int j=0;j<4;j++) packed[i][j]=12345;
    int n=0;
    for (int i=0;i<pd->uniform_count;i++) {
        const MOJOSHADER_uniform *u=&pd->uniforms[i]; if(u->constant) continue;
        assert(u->type==MOJOSHADER_UNIFORM_FLOAT);
        int count=u->array_count?u->array_count:1;
        assert(n+count<=2048 && u->index+count<=256);
        memcpy(packed+n,globals+u->index,count*16); n+=count;
    }
    id<MTLBuffer> constants=[dev newBufferWithBytes:packed length:sizeof packed options:MTLResourceStorageModeShared];
    MTLTextureDescriptor *td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:1 height:1 mipmapped:NO];
    td.storageMode=MTLStorageModeShared; td.usage=MTLTextureUsageRenderTarget;
    id<MTLTexture> target=[dev newTextureWithDescriptor:td]; id<MTLCommandQueue> q=[dev newCommandQueue];
    const int addresses[]={765,0,4,5,6,-1,-56,-57,195,199,200,-60,-61};
    for (unsigned which=0;which<2;which++) for (unsigned a=0;a<sizeof addresses/sizeof *addresses;a++) {
        int index=(which?60:56)+addresses[a];
        float vertices[3][8]={{-1,-1,0,1},{3,-1,0,1},{-1,3,0,1}};
        for(int i=0;i<3;i++) vertices[i][4]=addresses[a];
        id<MTLCommandBuffer> cb=[q commandBuffer]; MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=target; pass.colorAttachments[0].loadAction=MTLLoadActionClear; pass.colorAttachments[0].storeAction=MTLStoreActionStore;
        id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass]; [enc setRenderPipelineState:ps];
        [enc setVertexBuffer:constants offset:0 atIndex:0]; [enc setVertexBytes:vertices length:sizeof vertices atIndex:1];
        [enc setFragmentBytes:&which length:sizeof which atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [enc endEncoding]; [cb commit]; [cb waitUntilCompleted];
        assert(cb.status==MTLCommandBufferStatusCompleted);
        float result[4]; [target getBytes:result bytesPerRow:16 fromRegion:MTLRegionMake2D(0,0,1,1) mipmapLevel:0];
        for(int j=0;j<4;j++) {
            float expected=index<0||index>=256?0:index==60?1+j:index==61?5+j:globals[index][j];
            if(result[j]!=expected) fprintf(stderr,"CTAB=%d base=%u address=%d component=%d: %g expected %g\n",ctab,which?60:56,addresses[a],j,result[j],expected);
            assert(result[j]==expected);
        }
    }
    MOJOSHADER_freeParseData(pd);
}
/* ps_1_4: texld (the sampler is the destination's number), a dependent read after phase, texcrd and _dw, run on the GPU */
static void ps_1_4(id<MTLDevice> dev)
{
    const uint32_t code[] = {
        0xffff0104,
        0x42, 0x800f0000, 0xb0e40000,              // texld r0, t0
        0x40, 0x80070001, 0xb0e40001,              // texcrd r1.xyz, t1
        0x0000fffd,                                // phase
        0x42, 0x800f0002, 0x80e40001,              // texld r2, r1
        0x40, 0x80030003, 0xbaf40002,              // texcrd r3.xy, t2_dw.xyw
        0x02, 0x800f0000, 0x80e40000, 0x80e40002,  // add r0, r0, r2
        0x02, 0x80030000, 0x80e40000, 0x80e40003,  // add r0.xy, r0, r3
        0x0000ffff
    };
    const MOJOSHADER_parseData *pd=MOJOSHADER_parse("metal","ps14",(const unsigned char *)code,sizeof code,0,0,0,0,0,0,0);
    for (int i=0;i<pd->error_count;i++) fprintf(stderr,"%s\n",pd->errors[i].error);
    assert(pd->error_count==0); assert(pd->sampler_count==2);
    NSString *source=[[NSString stringWithUTF8String:pd->output] stringByAppendingString:
        @"\nstruct VO { float4 p [[position]]; float4 a [[user(texcoord0)]]; float4 b [[user(texcoord1)]]; float4 c [[user(texcoord2)]]; };\n"
        "vertex VO tri(uint i [[vertex_id]]) { VO o; o.p=float4(i==1?3:-1,i==2?3:-1,0,1);\n"
        "o.a=float4(0.75,0.5,0,1); o.b=float4(0.25,0.5,9,1); o.c=float4(2,6,5,4); return o; }\n"];
    NSError *err=nil; id<MTLLibrary> lib=[dev newLibraryWithSource:source options:nil error:&err];
    if (!lib) NSLog(@"%@\n%@",err,source); assert(lib);
    MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new];
    d.vertexFunction=[lib newFunctionWithName:@"tri"]; d.fragmentFunction=[lib newFunctionWithName:@"ps14"];
    d.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA32Float;
    id<MTLRenderPipelineState> ps=[dev newRenderPipelineStateWithDescriptor:d error:&err]; if(!ps) NSLog(@"%@",err); assert(ps);
    MTLTextureDescriptor *td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:2 height:1 mipmapped:NO];
    td.storageMode=MTLStorageModeShared; td.usage=MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget;
    id<MTLTexture> t0=[dev newTextureWithDescriptor:td], t2=[dev newTextureWithDescriptor:td], target=[dev newTextureWithDescriptor:td];
    const float a[8]={100,100,100,100, 1,2,3,4}, b[8]={10,20,30,40, 100,100,100,100};
    [t0 replaceRegion:MTLRegionMake2D(0,0,2,1) mipmapLevel:0 withBytes:a bytesPerRow:32];
    [t2 replaceRegion:MTLRegionMake2D(0,0,2,1) mipmapLevel:0 withBytes:b bytesPerRow:32];
    id<MTLSamplerState> s=[dev newSamplerStateWithDescriptor:[MTLSamplerDescriptor new]];
    id<MTLCommandBuffer> cb=[[dev newCommandQueue] commandBuffer]; MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=target; pass.colorAttachments[0].loadAction=MTLLoadActionClear; pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass]; [enc setRenderPipelineState:ps];
    [enc setFragmentTexture:t0 atIndex:0]; [enc setFragmentTexture:t2 atIndex:2]; [enc setFragmentSamplerState:s atIndex:0]; [enc setFragmentSamplerState:s atIndex:2];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [enc endEncoding]; [cb commit]; [cb waitUntilCompleted];
    assert(cb.status==MTLCommandBufferStatusCompleted);
    float r[4]; [target getBytes:r bytesPerRow:32 fromRegion:MTLRegionMake2D(0,0,1,1) mipmapLevel:0];
    const float want[4]={1+10+0.5f, 2+20+1.5f, 33, 44};   /* t0's second texel + t2's first + (2,6)/4 */
    for (int j=0;j<4;j++) { if (fabsf(r[j]-want[j])>1e-4f) fprintf(stderr,"ps_1_4 component %d: %g expected %g\n%s\n",j,r[j],want[j],pd->output); assert(fabsf(r[j]-want[j])<=1e-4f); }
    MOJOSHADER_freeParseData(pd);
}
int main(void)
{
    @autoreleasepool {
        expp_components();
        id<MTLDevice> dev=MTLCreateSystemDefaultDevice(); if(!dev) return 77;
        relative_constants(dev,1); relative_constants(dev,0); ps_1_4(dev);
        puts("Metal: relative constants preserve signed addressing and DEF overrides, and zero out-of-range reads with/without CTAB");
        puts("Metal: ps_1_4 texld, dependent reads, texcrd and projected coordinates");
    }
    return 0;
}
