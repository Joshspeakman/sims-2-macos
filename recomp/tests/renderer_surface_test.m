// A colour target the game draws into starts black (every mip level and cube face): screen effects that draw into part of
// a texture filter the untouched rest in at its edge. Plain textures, mip aliases and depth buffers are left alone.
#import "../../src/renderer/renderer.m"
#include <assert.h>

// Each new colour allocation starts magenta, so a driver that hands out zeroed memory cannot hide a missing clear.
@interface PoisonDevice : NSProxy
@property(nonatomic, strong) id<MTLDevice> real;
@end
@implementation PoisonDevice
- (NSMethodSignature *)methodSignatureForSelector:(SEL)s { return [(id)self.real methodSignatureForSelector:s]; }
- (void)forwardInvocation:(NSInvocation *)i { [i invokeWithTarget:self.real]; }
- (id<MTLTexture>)newTextureWithDescriptor:(MTLTextureDescriptor *)descriptor
{
    id<MTLTexture> texture = [self.real newTextureWithDescriptor:descriptor];
    if (descriptor.pixelFormat == MTLPixelFormatBGRA8Unorm && descriptor.sampleCount == 1 && (descriptor.usage & MTLTextureUsageRenderTarget)) {
        id<MTLCommandBuffer> cb = [[self.real newCommandQueue] commandBuffer]; NSUInteger slices = texture.textureType == MTLTextureTypeCube ? 6 : 1;
        for (NSUInteger slice = 0; slice < slices; slice++) for (NSUInteger mip = 0; mip < texture.mipmapLevelCount; mip++) {
            MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
            p.colorAttachments[0].texture = texture; p.colorAttachments[0].slice = slice; p.colorAttachments[0].level = mip;
            p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
            p.colorAttachments[0].clearColor = MTLClearColorMake(1, 0, 1, 1);
            [[cb renderCommandEncoderWithDescriptor:p] endEncoding];
        }
        [cb commit]; [cb waitUntilCompleted]; assert(!cb.error);
    }
    return texture;
}
@end
enum { MAGENTA = 0xffff00ffu, BLACK = 0xff000000u, GREEN = 0xff00ff00u, CUBE = 1, DRAWN = 2 };
static void create_surface(DSRRenderer *r, uint32_t id, uint32_t kind, uint32_t format, uint32_t parent, uint32_t level, uint32_t levels, uint32_t face, uint32_t flags)
{
    uint32_t edge = 32u >> level, p[] = {id, edge, edge, kind, format, parent, level, levels, face, flags};
    dsr_renderer_exec(r, DSR_SURFACE_CREATE, (const uint8_t *)p, sizeof p);
}
static uint32_t pixel(DSRRenderer *r, uint32_t surface_id, NSUInteger slice, NSUInteger mip, NSUInteger x, NSUInteger y)
{
    dsr_renderer_flush(r, 1); if (r->last_cb) assert(!r->last_cb.error);
    id<MTLBuffer> out = [r->dev newBufferWithLength:256 options:MTLResourceStorageModeShared];
    id<MTLCommandBuffer> cb = [r->q commandBuffer]; id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    [blit copyFromTexture:r->s[surface_id].tex sourceSlice:slice sourceLevel:mip sourceOrigin:MTLOriginMake(x, y, 0)
               sourceSize:MTLSizeMake(1, 1, 1) toBuffer:out destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256];
    [blit endEncoding]; [cb commit]; [cb waitUntilCompleted]; assert(!cb.error);
    return *(uint32_t *)out.contents;
}
int main(void)
{
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) { puts("Surface initialization: no Metal device, skipped"); return 77; }
        PoisonDevice *poison = [PoisonDevice alloc]; poison.real = device;
        DSRRenderer *r = dsr_renderer_create((id<MTLDevice>)poison);
        create_surface(r, 1, 3, 1, 0, 0, 3, 0, DRAWN);             // a texture the game draws into
        create_surface(r, 2, 3, 2, 0, 0, 3, 0, CUBE | DRAWN);
        create_surface(r, 3, 1, 1, 0, 0, 1, 0, 0);                 // a target of its own (the back buffer)
        create_surface(r, 4, 3, 1, 0, 0, 3, 0, 0);                 // a plain texture: its picture is uploaded, no pass spent on it
        create_surface(r, 5, 2, 3, 0, 0, 1, 0, 0);                 // a depth buffer
        for (NSUInteger mip = 0; mip < 3; mip++) {
            NSUInteger edge = (32u >> mip) - 1;
            assert(pixel(r, 1, 0, mip, edge, 0) == BLACK && pixel(r, 1, 0, mip, 0, edge) == BLACK);
            for (NSUInteger face = 0; face < 6; face++) assert(pixel(r, 2, face, mip, edge, edge) == BLACK);
            assert(pixel(r, 4, 0, mip, 0, 0) == MAGENTA);
        }
        assert(pixel(r, 3, 0, 0, 31, 31) == BLACK);
        // a picture in part of the target leaves black round it; a mip alias made later keeps the picture
        uint32_t upload[6 + 16 * 16] = {1, 0, 0, 16, 16, 16 * 4};
        for (int k = 6; k < 6 + 16 * 16; k++) upload[k] = GREEN;
        dsr_renderer_exec(r, DSR_SURFACE_UPLOAD, (const uint8_t *)upload, sizeof upload);
        create_surface(r, 6, 3, 1, 1, 1, 0, 0, DRAWN);
        assert(pixel(r, 1, 0, 0, 15, 15) == GREEN && pixel(r, 1, 0, 0, 16, 15) == BLACK && pixel(r, 1, 0, 0, 15, 16) == BLACK);
        puts("Surface initialization: targets, mips and cube faces start black; plain textures and aliases untouched");
    }
    return 0;
}
