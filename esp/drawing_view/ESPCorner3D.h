//
//  ESPCorner3D.h
//  3D бокс в стиле уголков.
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

@class NSMutableArray;

#ifdef __cplusplus
extern "C" {
#endif

void ESPCorner3D_Add(mach_vm_address_t player_addr, task_t task, mach_vm_address_t camera,
                     CGFloat w2sW, CGFloat w2sH, int fillStyle,
                     CGFloat boxHue, CGFloat boxBrightness,
                     CGFloat gradTopHue, CGFloat gradTopBright, CGFloat gradBotHue, CGFloat gradBotBright,
                     NSMutableArray *outSegments);

#ifdef __cplusplus
}
#endif
