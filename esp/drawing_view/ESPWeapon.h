//
//  ESPWeapon.h
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

typedef struct {
    CGPoint position;
    int weaponID;
} ESPWeaponInfo;

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPWeapon_Add(mach_vm_address_t player_addr, task_t task,
                   mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                   NSMutableArray *outWeaponInfo);

#ifdef __cplusplus
}
#endif
