//
//  ESPDroppedWeapon.h
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

typedef struct {
    CGPoint position;
    int weaponID;
    int currentAmmo;
    int maxAmmo;
} ESPDroppedWeaponInfo;

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPDroppedWeapon_Render(task_t task, mach_vm_address_t unityBase,
                             mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                             NSMutableArray *outWeaponInfo);

#ifdef __cplusplus
}
#endif
