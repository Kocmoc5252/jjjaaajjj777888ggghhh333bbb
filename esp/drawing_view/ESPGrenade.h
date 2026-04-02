//
//  ESPGrenade.h
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

typedef struct {
    CGPoint position;
    int grenadeID;
    float lifeTime;
    bool isActive;
} ESPGrenadeInfo;

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPGrenade_Update(task_t task, mach_vm_address_t unityBase, float deltaTime);
void ESPGrenade_Render(mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                       task_t task, NSMutableArray *outGrenadeInfo);
void ESPGrenade_Clear(void);

#ifdef __cplusplus
}
#endif
