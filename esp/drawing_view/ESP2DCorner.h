//
//  ESP2DCorner.h
//  2D Corner Box ESP - бокс с углами вместо полных линий
//

#import <UIKit/UIKit.h>
#import <mach/mach.h>

#ifdef __cplusplus
extern "C" {
#endif

void ESP2DCorner_Add(mach_vm_address_t player_addr, task_t task,
                     mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                     int fillStyle, CGFloat boxHue, CGFloat boxBrightness,
                     CGFloat gradTopHue, CGFloat gradTopBright, CGFloat gradBotHue, CGFloat gradBotBright,
                     NSMutableArray *outSegments);

#ifdef __cplusplus
}
#endif
