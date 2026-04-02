//
//  ESPRain.h
//  Дождь в мировых координатах: рандомные точки в видимости игрока,
//  WorldToScreen → отрисовка по экранной матрице.
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

// Forward declaration
struct ESPSkeletonSegment;

void ESPRain_Update(mach_vm_address_t localPlayer, mach_vm_address_t camera, task_t task,
                    CGFloat w2sW, CGFloat w2sH, float deltaTime);
void ESPRain_Render(mach_vm_address_t camera, task_t task, CGFloat w2sW, CGFloat w2sH,
                    NSMutableArray *outSegments);
void ESPRain_Clear(void);
void ESPRain_SetEnabled(BOOL enabled);
BOOL ESPRain_IsEnabled(void);
void ESPRain_SetGlowEnabled(BOOL enabled);
BOOL ESPRain_IsGlowEnabled(void);

#ifdef __cplusplus
}
#endif
