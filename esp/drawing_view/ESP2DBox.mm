//
//  ESP2DBox.mm
//  2D Box - классический плоский прямоугольник вокруг игрока
//

#import "ESP2DBox.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"

static const float kBoxHeight = 1.55f;
static const float kBoxHalfW = 0.28f;

void ESP2DBox_Add(mach_vm_address_t player_addr, task_t task,
                  mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                  int fillStyle, CGFloat boxHue, CGFloat boxBrightness,
                  CGFloat gradTopHue, CGFloat gradTopBright, CGFloat gradBotHue, CGFloat gradBotBright,
                  NSMutableArray *outSegments)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outSegments) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    // Use fixed box dimensions in WORLD coordinates (like 3D box)
    float cx = root.x, cz = root.z;
    float bottomY = root.y;
    float topY = root.y + kBoxHeight;
    float hw = kBoxHalfW;
    
    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) return CGPointMake(-1e6f, -1e6f);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };

    // Project 4 corners of the box to screen (like 3D box but only bottom and top center)
    CGPoint bottomLeft = w2s(Vector3(cx - hw, bottomY, cz));
    CGPoint bottomRight = w2s(Vector3(cx + hw, bottomY, cz));
    CGPoint topLeft = w2s(Vector3(cx - hw, topY, cz));
    CGPoint topRight = w2s(Vector3(cx + hw, topY, cz));
    
    if (bottomLeft.x < -1e5f || bottomRight.x < -1e5f || topLeft.x < -1e5f || topRight.x < -1e5f) return;
    
    // Calculate bounding box from projected corners
    CGFloat minX = fmin(fmin(bottomLeft.x, bottomRight.x), fmin(topLeft.x, topRight.x));
    CGFloat maxX = fmax(fmax(bottomLeft.x, bottomRight.x), fmax(topLeft.x, topRight.x));
    CGFloat minY = fmin(fmin(bottomLeft.y, bottomRight.y), fmin(topLeft.y, topRight.y));
    CGFloat maxY = fmax(fmax(bottomLeft.y, bottomRight.y), fmax(topLeft.y, topRight.y));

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

    // Create 2D box as 4 line segments (outline)
    ESPSkeletonSegment segments[4];
    
    // Top line
    segments[0].a = CGPointMake(minX, minY);
    segments[0].b = CGPointMake(maxX, minY);
    
    // Right line
    segments[1].a = CGPointMake(maxX, minY);
    segments[1].b = CGPointMake(maxX, maxY);
    
    // Bottom line
    segments[2].a = CGPointMake(maxX, maxY);
    segments[2].b = CGPointMake(minX, maxY);
    
    // Left line
    segments[3].a = CGPointMake(minX, maxY);
    segments[3].b = CGPointMake(minX, minY);

    for (int i = 0; i < 4; i++) {
        [outSegments addObject:[NSValue valueWithBytes:&segments[i] objCType:@encode(ESPSkeletonSegment)]];
    }
}
