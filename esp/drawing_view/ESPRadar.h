//
//  ESPRadar.h
//  Радар со стрелками к противникам за спиной.
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPRadar_Add(mach_vm_address_t player_addr, task_t task,
                  mach_vm_address_t camera, mach_vm_address_t localPlayer,
                  CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments);

void ESPRadar_AddCircle(CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments);
void ESPRadar_AddCenterDecor(CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments);

#ifdef __cplusplus
}
#endif
