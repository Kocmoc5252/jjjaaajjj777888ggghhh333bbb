//
//  ESPSnapline.h
//  Линия от верха экрана до бокса.
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPSnapline_Add(mach_vm_address_t player_addr, task_t task, mach_vm_address_t camera,
                    CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments);

#ifdef __cplusplus
}
#endif
