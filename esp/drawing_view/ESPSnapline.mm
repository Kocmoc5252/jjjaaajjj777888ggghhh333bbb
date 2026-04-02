//
//  ESPSnapline.mm — линия от верха экрана до бокса.
//

#import "ESPSnapline.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"

#pragma mark - Constants

static const float kBoxHeight = 1.55f;

#pragma mark - Public

void ESPSnapline_Add(mach_vm_address_t player_addr, task_t task, mach_vm_address_t camera,
                    CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outSegments) return;

    Vector3 root;
    if (!ESPPlayerPosition_Get(player_addr, task, &root)) return;

    float cx = root.x, cz = root.z;
    float topY = root.y + kBoxHeight;
    Vector3 topCenter(cx, topY, cz);
    Vector3 sc = WorldToScreen(topCenter, camera, w2sW, w2sH, task);
    if (sc.z < 0.9f) return;

    CGPoint from = CGPointMake(w2sW / 2.0f, 0.0f);
    CGPoint to = CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    ESPSkeletonSegment seg = { from, to };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}
