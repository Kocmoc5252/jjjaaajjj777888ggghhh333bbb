//
//  ESPCorner3D.mm — 3D бокс в стиле уголков.
//

#import "ESPCorner3D.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"

#pragma mark - Constants

static const float kBoxHeight   = 1.55f;
static const float kBoxHalfW    = 0.28f;
static const float kCornerFrac  = 0.38f;

static const int kEdges[12][2] = {
    {0,1},{1,2},{2,3},{3,0}, {4,5},{5,6},{6,7},{7,4}, {0,4},{1,5},{2,6},{3,7}
};

#pragma mark - Helpers

static void addSegment(CGPoint a, CGPoint b, NSMutableArray *outSegments)
{
    if (a.x < -1e5f || b.x < -1e5f) return;
    ESPSkeletonSegment seg = { a, b };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

static inline CGPoint pointMix(CGPoint a, CGPoint b, float t)
{
    return CGPointMake((CGFloat)(a.x + t * (b.x - a.x)), (CGFloat)(a.y + t * (b.y - a.y)));
}

#pragma mark - Public

void ESPCorner3D_Add(mach_vm_address_t player_addr, task_t task, mach_vm_address_t camera,
                     CGFloat w2sW, CGFloat w2sH, int fillStyle,
                     CGFloat boxHue, CGFloat boxBrightness,
                     CGFloat gradTopHue, CGFloat gradTopBright, CGFloat gradBotHue, CGFloat gradBotBright,
                     NSMutableArray *outSegments)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outSegments) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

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

    for (int i = 0; i < 12; i++) {
        CGPoint a = p[kEdges[i][0]], b = p[kEdges[i][1]];
        addSegment(a, pointMix(a, b, kCornerFrac), outSegments);
        addSegment(b, pointMix(b, a, kCornerFrac), outSegments);
    }
}
