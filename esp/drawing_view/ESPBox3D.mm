//
//  ESPBox3D.mm
//  Полный 3D бокс вокруг игрока.
//

#import "ESPBox3D.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"

#pragma mark - Constants

static const float kBoxHeight = 1.55f;
static const float kBoxHalfW  = 0.28f;
static const uint32_t kViewOffset     = 0x48;
static const uint32_t kBipedmapOffset = 0x48;

#pragma mark - Helpers

// Unused helper functions removed - getHeadPosition and getBodyPosition

static void addSegment(CGPoint a, CGPoint b, NSMutableArray *outSegments)
{
    if (a.x < -1e5f || b.x < -1e5f) return;
    ESPSkeletonSegment seg = { a, b };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

#pragma mark - Public

void ESPBox3D_Add(mach_vm_address_t player_addr, task_t task, mach_vm_address_t camera,
                  CGFloat w2sW, CGFloat w2sH, int fillStyle,
                  CGFloat boxHue, CGFloat boxBrightness,
                  CGFloat gradTopHue, CGFloat gradTopBright, CGFloat gradBotHue, CGFloat gradBotBright,
                  NSMutableArray *outSegments)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outSegments) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    // Use fixed box dimensions (not dependent on distance)
    float cx = root.x, cz = root.z;
    float bottomY = root.y;
    float topY = root.y + kBoxHeight;
    float hw = kBoxHalfW, hd = kBoxHalfW;

    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) return CGPointMake(-1e6f, -1e6f);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };

    CGPoint p[8];
    p[0] = w2s(Vector3(cx - hw, bottomY, cz - hd));
    p[1] = w2s(Vector3(cx + hw, bottomY, cz - hd));
    p[2] = w2s(Vector3(cx + hw, bottomY, cz + hd));
    p[3] = w2s(Vector3(cx - hw, bottomY, cz + hd));
    p[4] = w2s(Vector3(cx - hw, topY, cz - hd));
    p[5] = w2s(Vector3(cx + hw, topY, cz - hd));
    p[6] = w2s(Vector3(cx + hw, topY, cz + hd));
    p[7] = w2s(Vector3(cx - hw, topY, cz + hd));

    // Find bounding box for fill
    CGFloat minX = p[0].x, maxX = p[0].x;
    CGFloat minY = p[0].y, maxY = p[0].y;
    for (int i = 1; i < 8; i++) {
        if (p[i].x < minX) minX = p[i].x;
        if (p[i].x > maxX) maxX = p[i].x;
        if (p[i].y < minY) minY = p[i].y;
        if (p[i].y > maxY) maxY = p[i].y;
    }

    // Add fill if needed (before outline)
    if (fillStyle > 0) {
        NSMutableDictionary *fillInfo = [NSMutableDictionary dictionary];
        fillInfo[@"isFill"] = @YES;
        fillInfo[@"fillStyle"] = @(fillStyle);
        fillInfo[@"minX"] = @(minX);
        fillInfo[@"minY"] = @(minY);
        fillInfo[@"maxX"] = @(maxX);
        fillInfo[@"maxY"] = @(maxY);
        fillInfo[@"boxHue"] = @(boxHue);
        fillInfo[@"boxBrightness"] = @(boxBrightness);
        fillInfo[@"boxGradientTopHue"] = @(gradTopHue);
        fillInfo[@"boxGradientTopBrightness"] = @(gradTopBright);
        fillInfo[@"boxGradientBottomHue"] = @(gradBotHue);
        fillInfo[@"boxGradientBottomBrightness"] = @(gradBotBright);
        [outSegments addObject:fillInfo];
    }

    addSegment(p[0], p[1], outSegments); addSegment(p[1], p[2], outSegments); addSegment(p[2], p[3], outSegments); addSegment(p[3], p[0], outSegments);
    addSegment(p[4], p[5], outSegments); addSegment(p[5], p[6], outSegments); addSegment(p[6], p[7], outSegments); addSegment(p[7], p[4], outSegments);
    addSegment(p[0], p[4], outSegments); addSegment(p[1], p[5], outSegments); addSegment(p[2], p[6], outSegments); addSegment(p[3], p[7], outSegments);
}
