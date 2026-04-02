//
//  ESPBulletTracer.h
//  Трассеры пуль
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import "../helpers/Vector3.h"

struct BulletHit {
    Vector3 start;
    Vector3 end;
    float lifetime;
    float opacity;  // For fade in/out animation

    BulletHit(Vector3 s, Vector3 e) : start(s), end(e), lifetime(2.0f), opacity(0.0f) {}
};

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPBulletTracer_Update(mach_vm_address_t localPlayer, task_t task, float deltaTime);
void ESPBulletTracer_Render(mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                            task_t task, NSMutableArray *outSegments);
void ESPBulletTracer_Clear(void);
void ESPBulletTracer_SetEnabled(BOOL enabled);
BOOL ESPBulletTracer_IsEnabled(void);
void ESPBulletTracer_SetGlowEnabled(BOOL enabled);
BOOL ESPBulletTracer_IsGlowEnabled(void);

#ifdef __cplusplus
}
#endif
