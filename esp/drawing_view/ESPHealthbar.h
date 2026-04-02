//
//  ESPHealthbar.h
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPHealthbar_Add(mach_vm_address_t player_addr, task_t task,
                      mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                      CGFloat fadeAlpha,
                      NSMutableArray *outHealthbarInfos);

#ifdef __cplusplus
}
#endif
