//
//  ESPSkeleton.h
//  Скелет игрока: view = player+0x48, write(view+0x30,true), bipedmap = view+0x48, кости по офсетам.
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPSkeleton_Add(mach_vm_address_t player_addr, task_t task,
                    mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                    NSMutableArray *outSegments);

#ifdef __cplusplus
}
#endif
